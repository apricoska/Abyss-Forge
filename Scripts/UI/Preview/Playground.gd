# Playground.gd
# Режим Character — песочница как в Barotrauma: персонаж из файлов игры в бесконечном отсеке подлодки, управление как в игре
# (A/D — идти, Shift — бежать, Ctrl — присесть, в воде W/S — вверх/вниз, правая кнопка — целиться, левая — использовать,
# 1–0 — взять предмет из слота в руки, E — подобрать с пола, пробел — обмякнуть), инвентарь человека с перетаскиванием
# (патрон или магазин — на оружие, одежду — в её слот, за пределы инвентаря — бросить на пол) и предметы со своим состоянием:
# магазин тратит condition и выдаёт новые патроны (SpawnItem), <Use/> на содержимое выпускает все патроны разом.
# Персонаж (CharacterRig) всегда смотрит вправо в своих координатах; когда он поворачивается налево, картинка
# отражается (как ragdoll.Flip в игре): мир W ↔ рэгдолл P через _anchor_w/_anchor_p и facing
class_name Playground
extends RefCounted

const ROOM_HEIGHT = 380.0                        # высота отсека, пиксели
const WALL_TEXTURE = "Content/Map/backgroundwalls1.png"
const WALL_RECT = Rect2(1, 1, 830, 414)          # FF_Wall_B в StructurePrefabs.xml, texturescale 0.5
const STRUCTURE_TEXTURE = "Content/Map/LargeInsideWalls.png"
const STRUCTURE_RECT = Rect2(0, 0, 1024, 96)     # ff_x_wall, scale 0.5 — пол и потолок
# Комната песочницы: стены подлодки из StructurePrefabs.xml, их оттенок, оттенок пола и цвет темноты при «Lights off»
const SCENES = {
	"submarine": {"name": "Submarine", "wall": "Content/Map/backgroundwalls1.png", "rect": Rect2(1, 1, 830, 414), "tint": Color(0.62, 0.64, 0.66), "floor": Color.WHITE, "dark": Color(0.06, 0.065, 0.08)},
}
const ROOM_AMBIENT = Color(0.2, 0.22, 0.25)        # в отсеке с лампами: вне их света — полутьма, как в игре
const FLOW_SOUND = "Content/Sounds/Water/FlowLarge.ogg"
const FIRE_SOUND = "Content/Sounds/FireMedium.ogg"
const CREAK_SOUNDS = ["Content/Sounds/Damage/Creak1.ogg", "Content/Sounds/Damage/Creak2.ogg", "Content/Sounds/Damage/Creak3.ogg", "Content/Sounds/Damage/Creak4.ogg"]
const CHOKE_SOUND = "Content/Sounds/HUMAN_chokeMale1.ogg"
const SLOT_ICON_TEXTURE = "Content/UI/MainIconsAtlas.png"
const SLOT_ICONS = {"Headset": Rect2(386, 130, 124, 124), "InnerClothes": Rect2(514, 130, 124, 124), "Card": Rect2(642, 130, 124, 124),
	"Head": Rect2(898, 130, 124, 124), "OuterClothes": Rect2(258, 130, 124, 124)}
const HAND_ICON = Rect2(762, 0, 128, 128)        # CharacterInventory.LimbSlotIcons[RightHand], InventoryUIAtlas
const PICKUP_RANGE = 140.0
const DEFAULT_OUTFIT = ["commonerclothes3", "headset"]
# Что надеть на манекен (их <damagemodifier> снижают урон); "item" — выбранный в проекте предмет
const DUMMY_ARMORS = {"none": ["Clothes only", []], "vest": ["Body armor + helmet", ["bodyarmor", "ballistichelmet1"]],
	"diving": ["Diving suit", ["divingsuit"]], "combat": ["Combat diving suit", ["combatdivingsuit"]], "exo": ["Exosuit", ["exosuit"]],
	"item": ["This item (if worn)", []]}
const USE_REPEAT = 0.3
const INDICATORS = "Content/UI/ContainerIndicators.png"
# ContainedStateIndicator.<стиль> в Content/UI/style.xml: [полоса, пустая полоса]
const INDICATOR_RECTS = {"default": [Rect2(1, 1, 120, 29), Rect2(133, 1, 120, 29)], "bullet": [Rect2(1, 62, 120, 29), Rect2(133, 62, 120, 29)],
	"tank": [Rect2(1, 93, 120, 29), Rect2(133, 93, 120, 29)], "explosive": [Rect2(1, 31, 120, 29), Rect2(133, 31, 120, 29)],
	"battery": [Rect2(2, 186, 120, 29), Rect2(134, 186, 120, 29)], "spear": [Rect2(2, 124, 120, 29), Rect2(134, 124, 120, 29)],
	"syringe": [Rect2(2, 155, 120, 29), Rect2(134, 155, 120, 29)]}
const COLOR_EMPTY = Color8(245, 105, 105)      # GUIStyle.ColorInventoryEmpty / Half / Full / Background
const COLOR_HALF = Color8(243, 162, 50)
const COLOR_FULL = Color8(96, 222, 146)
const COLOR_BACKGROUND = Color8(56, 56, 56)
const WATER_BUMP = "Content/Effects/waterbump.png"
const WATER_AMBIENCE = "Content/Sounds/Water/WaterAmbienceIn.ogg"

var p                                            # ItemPreview: рисование, спрайты, данные предметов
var inventory := CharacterInventory.new()
var world_items: Array = []                      # лежат на полу: {inst, pos, vel}
var flooded := false
var facing := 1.0
var _anchor_w := 0.0
var _anchor_p := 0.0
var _shifted := 0.0
var _camera := Vector2(0, 170)
var camera_offset := Vector2.ZERO                # сдвиг камеры средней кнопкой
var aim_target := Vector2(300, 150)              # курсор в мире
var aim_down := false
var use_down := false
var low_skill := false
var dummy := DummyTarget.new()
var dummy_on := false
# Манекен — второй персонаж (в той же одежде по умолчанию), стоит перед игроком и смотрит на него
var dummy_rig: CharacterRig
var _d_facing := -1.0
var _d_anchor_w := 0.0
var _d_anchor_p := 0.0
var _dummy_wear: Array = []
var dummy_armor := "none"
var _seen_version := -1                          # какую правку предметов уже учли
var _wave_pos := Vector2.ZERO                     # течение воды (WaterRenderer.WavePos)
var _bubble_timer := 0.0
var _ambience: AudioStreamPlayer
var scene := "submarine"                         # какая комната (SCENES)
var _edit_flash := 0.0                           # правку только что подхватили — короткая вспышка вокруг персонажа
var _step_sign := 0.0
var _propel := Vector2.ZERO                       # скутер тянет (м/с, в осях рэгдолла)
var _bubble_emit := 0.0
var speed := {"walk": 1.0, "swim": 1.0, "multiplier": 1.0}   # как быстро персонаж ходит и плавает (от предметов)
# Состояние предмета в руках (как поля Holdable / RangedWeapon / MeleeWeapon / Throwable в игре)
var _controls_inst: ItemInstance
var _reload := 0.0
var _charge := 0.0
var _hit_pos := 0.0
var _hitting := false
var _melee_hit_done := false
var _throw_angle := -PI / 2.0
var _throw_state := 0
var _use_repeat := 0.0
var out_of_ammo := false
var _cmd := {}
var _charge_player: AudioStreamPlayer
var _charge_file := ""
var _wear_cache := {}                            # ItemInstance → спрайты одежды
# Инвентарь на экране
var _slot_rects: Array = []                      # [{key, rect}]: key — номер обычного слота, имя личного или {sub, ci, i}
var _hud_rect := Rect2()
var _hud_base := Rect2()                         # инвентарь без открытых вложенных слотов (по нему ставится камера)
var _c: CanvasItem                               # слой, на котором сейчас рисуется интерфейс
var _drag = null                                 # {items, from, start, moved}
var _open_key = null                             # чей вложенный инвентарь открыт (номер или имя слота)
var _open_timer := 0.0                           # сколько ещё держать его открытым, когда мышь ушла (HideTimer)
var room := SubRoom.new()                         # отсек подлодки вместо манекена
var room_on := false
var dark := false
var _noise := _perlin()                           # мерцание света и покачивание предмета в руках (PerlinNoise игры)

static func _perlin() -> FastNoiseLite:
	var n = FastNoiseLite.new(); n.noise_type = FastNoiseLite.TYPE_PERLIN; n.frequency = 1.0
	return n                                # свет в отсеке выключен — видно свечение предметов
var _time := 0.0
var _mouse := Vector2.ZERO

func _init(preview):
	p = preview

func rig() -> CharacterRig:
	return p.rig

func effects() -> EffectsSim:
	return p.effects

# ---------- мир ↔ рэгдолл ----------

func p_to_w(v: Vector2) -> Vector2:
	return Vector2(_anchor_w + facing * (v.x - _anchor_p), v.y)

func w_to_p(v: Vector2) -> Vector2:
	return Vector2(_anchor_p + facing * (v.x - _anchor_w), v.y)

# Направление (угол) из рэгдолла в мир
func angle_to_w(a: float) -> float:
	return a if facing > 0.0 else PI - a

func _ground() -> Vector2:
	return Vector2(rig().ground_offset(), 0)

# Плывущее тело смотрит назад (голова или ноги прошли вертикаль больше чем на 20°) — пора развернуться
static func turned_away(collider_rot: float) -> bool:
	return sin(-collider_rot) < -0.34

func character_x() -> float:
	return p_to_w(_ground()).x

func _flip(direction: float) -> void:
	var here = character_x()
	facing = direction
	_anchor_p = rig().ground_offset(); _anchor_w = here

# ---------- начало ----------

func reset() -> void:
	if not p.ensure_rig(): return
	rig().set_outfit([])
	rig().reset(flooded)
	facing = 1.0; _anchor_w = 0.0; _anchor_p = 0.0; _shifted = rig().shifted
	world_items.clear(); _wear_cache.clear(); _drag = null; _open_key = null
	camera_offset = Vector2.ZERO; _camera = Vector2(0, ROOM_HEIGHT * 0.45)
	inventory = CharacterInventory.new()
	for id in DEFAULT_OUTFIT:
		var clothes = ItemInstance.make(id)
		if clothes and not inventory.wear(clothes): inventory.give(clothes)
	var item: ItemData = p.ui.current_item
	p._play_item = item
	if item: give(item, true)
	_reset_weapon_state()
	if effects(): effects().clear()
	dummy.reset()
	if dummy_on: reset_dummy()
	if room_on: room.setup(character_x(), ROOM_HEIGHT)

# Быстрый набор для проверки: персонаж заново, предмет в руках с полными слотами (патроны, магазин, батарея),
# запас в инвентаре, напротив — манекен в выбранной броне
func quick_loadout(armor := "") -> void:
	reset()
	var held = inventory.held_item()
	if held: _load(held)
	out_of_ammo = false
	dummy_on = true; room_on = false
	if armor != "": dummy_armor = armor
	reset_dummy()

# ---------- манекен ----------

func dummy_to_w(v: Vector2) -> Vector2:
	return Vector2(_d_anchor_w + _d_facing * (v.x - _d_anchor_p), v.y)

func w_to_dummy(v: Vector2) -> Vector2:
	return Vector2(_d_anchor_p + _d_facing * (v.x - _d_anchor_w), v.y)

# Поставить манекен заново: в 2.6 м перед персонажем, лицом к нему, без повреждений
func reset_dummy() -> void:
	if dummy_rig == null: dummy_rig = CharacterRig.load_from(p.ui.game_folder())
	if dummy_rig == null: return
	dummy_rig.set_outfit([])
	dummy_rig.reset(flooded)
	_d_facing = -facing; _d_anchor_p = dummy_rig.ground_offset(); _d_anchor_w = character_x() + 260.0 * facing
	_dummy_wear = []
	for id in DEFAULT_OUTFIT:
		var data = p._find_item(id)
		if data: _dummy_wear += p.item_wearables(data)
	dummy.reset()
	dummy.modifiers = []; dummy.armor_name = ""
	var armor = []
	for id in DUMMY_ARMORS.get(dummy_armor, DUMMY_ARMORS.none)[1]:
		var data = p._find_item(id)
		if data: armor.append(data)
	if dummy_armor == "item" and p.ui.current_item and p._component(p.ui.current_item, "Wearable"): armor.append(p.ui.current_item)
	for data in armor:
		_dummy_wear += p.item_wearables(data)
		for comp in data.custom_components:
			if comp.component_name == "Wearable": dummy.modifiers += DummyTarget.modifiers_of(comp)
	if not armor.is_empty(): dummy.armor_name = ", ".join(armor.map(func(d): return p._display_name(d)))
	dummy.on_hit = _dummy_hit
	dummy.on_down = _dummy_down
	_update_dummy_bounds()

func _dummy_down() -> void:
	if dummy_rig: dummy_rig.stun(DummyTarget.DOWN_TIME)

# Попадание: ближайшую к точке часть тела толкает, оглушение (stun) — обмякает
func _dummy_hit(point: Vector2, push: float, stun: float) -> void:
	if dummy_rig == null: return
	var at = w_to_dummy(point)
	var best = "Torso"; var best_d = INF
	for type in dummy_rig.bodies:
		var d = (dummy_rig.bodies[type].pos * CharacterRig.PX).distance_to(at)
		if d < best_d: best = type; best_d = d
	if push != 0.0: dummy_rig.push(best, Vector2(push * _d_facing, 0.4) * 1.5)
	if stun > 0.0: dummy_rig.stun(stun)

func _update_dummy(dt: float) -> void:
	if not dummy_on: return
	if dummy_rig == null: reset_dummy()
	if dummy_rig == null: return
	var here = dummy_to_w(Vector2(dummy_rig.ground_offset(), 0)).x
	var was_water = dummy_rig.in_water
	dummy_rig.advance(dt, {"animation": "tread" if flooded else "stand"})
	if dummy_rig.in_water != was_water: _d_anchor_p = dummy_rig.ground_offset(); _d_anchor_w = here
	_update_dummy_bounds()

# Где тело манекена в мире (по нему попадают снаряды и удары)
func _update_dummy_bounds() -> void:
	var lo = Vector2(INF, INF); var hi = Vector2(-INF, -INF)
	for type in dummy_rig.bodies:
		var w = dummy_to_w(dummy_rig.bodies[type].pos * CharacterRig.PX)
		lo = Vector2(minf(lo.x, w.x), minf(lo.y, w.y)); hi = Vector2(maxf(hi.x, w.x), maxf(hi.y, w.y))
	dummy.bounds = Rect2(lo - Vector2(12, 12), hi - lo + Vector2(24, 24))
	dummy.x = dummy.bounds.get_center().x

func _draw_dummy() -> void:
	if dummy_rig == null: return
	var entries = dummy_rig.draw_entries(_dummy_wear)
	entries.sort_custom(func(a, b): return a.depth > b.depth)
	var g = Vector2(dummy_rig.ground_offset(), 0)
	for e in entries:
		p._draw_world_sprite(e, dummy_to_w(e.pos + g), e.rot if _d_facing > 0.0 else -e.rot, e.scale, e.modulate, _d_facing < 0.0)

# ---------- правки предметов ----------

# Предмет изменили в редакторе — экземпляры перечитывают его (слоты, health), одежда и картинки — заново
func _sync_items() -> void:
	if _seen_version >= 0 and p.mode == ItemPreview.Mode.CHARACTER: _edit_flash = 1.0
	_seen_version = p.ui.edit_version
	_wear_cache.clear()
	p._dropped_inst = null; p._storage_key = []
	var all = _all_items()
	for w in world_items: all.append(w.inst)
	for inst in all:
		for left in inst.sync(): _drop_to_world(left)

# Дать предмет: в руки (если можно) или надеть; оружию — пару запасных патронов/магазинов, чтобы было чем перезарядить
func give(data: ItemData, hold := false) -> ItemInstance:
	var inst = ItemInstance.new(data)
	if not CharacterInventory.can_hold(data) and p.is_wearable(data) and inventory.wear(inst): return inst
	if hold:
		# Руки освобождаются: то, что было только в руках, — в инвентарь или на пол
		for old in inventory.hands.duplicate():
			inventory.hands.erase(old)
			if not inventory.give(old) or old in inventory.hands:
				inventory.hands.erase(old); _drop_to_world(old)
		inventory.held = -1
	if not inventory.give(inst):
		_drop_to_world(inst); return inst
	if hold and CharacterInventory.can_hold(data):
		var key = inventory.find(inst)
		if key is int: inventory.held = key
		# Запас, чтобы было чем перезарядить: магазины или патроны первого слота
		var groups = ItemPreview.slot_groups(inst.comps[0]) if not inst.comps.is_empty() else []
		for id in _ammo_ids(data).slice(0, 1):
			for i in maxi(2, groups[0].count if not groups.is_empty() else 0):
				var spare = ItemInstance.make(id)
				if spare: inventory.give(spare)
	return inst

# Новое оружие, скафандр, фонарь в песочнице — сразу заряжены: небольшие группы слотов (патроны, баллоны, топливо,
# батарея) полны первым предметом, который в них подходит; большие (ящики, сумки) — пустые
func _load(inst: ItemInstance) -> void:
	for ci in inst.comps.size():
		for g in ItemPreview.slot_groups(inst.comps[ci]):
			if g.count > 6: continue
			var ids = []
			for rule in g.rules: ids += ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"])
			if ids.is_empty() or not inst.slots[ci][g.first].is_empty(): continue
			for k in 64:
				var part = ItemInstance.make(ids[0])
				if part == null or not inst.try_put(part, ci): break

func _ammo_ids(data: ItemData) -> Array:
	var ids = []
	for comp in data.custom_components:
		if comp.component_name == "ItemContainer":
			for g in ItemPreview.slot_groups(comp):
				for rule in g.rules:
					for id in ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"]):
						if id not in ids: ids.append(id)
	return ids

func _reset_weapon_state() -> void:
	_reload = 0.0; _charge = 0.0; _hit_pos = 0.0; _hitting = false; _throw_angle = -PI / 2.0; _throw_state = 0
	_use_repeat = 0.0; out_of_ammo = false
	_stop_charge_sound()

# ---------- шаг ----------

func update(dt: float) -> void:
	if p.ui.edit_version != _seen_version: _sync_items()
	var r = rig()
	var keys_on = p.has_focus()
	var move = 0.0; var vertical = 0.0
	var run = false; var crouch = false
	if keys_on:
		move = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		vertical = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		run = Input.is_physical_key_pressed(KEY_SHIFT)
		crouch = Input.is_physical_key_pressed(KEY_CTRL)
		if Input.is_physical_key_pressed(KEY_SPACE): r.stun(0.05)
	# В отсеке стены корпуса и закрытая дверь не пускают дальше
	if room_on and move != 0.0 and absf(room.clamp_move(character_x(), signf(move) * 14.0) - character_x()) < 2.0: move = 0.0
	# Целясь, персонаж смотрит на курсор; иначе — куда идёт
	var want = 0.0
	if aim_down and inventory.held_item() != null and absf(aim_target.x - character_x()) > 8.0: want = signf(aim_target.x - character_x())
	elif move != 0.0: want = signf(move)
	var aiming = aim_down and inventory.held_item() != null
	if flooded and r.in_water:
		if r.stun_time <= 0.0:
			if aiming:
				# Целясь в воде — сразу лицом к курсору; поза зеркалится, чтобы тело не прыгало, а дальше
				# поворачивается грудью к курсору (CharacterRig: aim_swim)
				# Курсор почти над головой — не крутиться туда-сюда: поворот, только если он заметно позади (40 px)
				var dx = aim_target.x - p_to_w(r.transforms()["Torso"].pos + _ground()).x
				if signf(dx) != facing and absf(dx) > 40.0: r.mirror_pose(); _flip(signf(dx))
			elif turned_away(r.collider_rot):
				# Как в игре: плывущий поворачивается, когда тело проходит вертикаль (через голову или через ноги)
				r.mirror_pose(); _flip(-facing)
	elif want != 0.0 and want != facing and r.stun_time <= 0.0: _flip(want)
	_cmd = _apply_swing(_update_controls(dt), dt)
	var hold = _hold()
	var animation = "stand"
	if flooded: animation = "tread" if move == 0.0 and vertical == 0.0 else ("swim_fast" if run else "swim")
	elif crouch: animation = "crouch"
	elif move != 0.0: animation = "run" if run else "walk"
	speed = speed_stats()
	if _propel != Vector2.ZERO and flooded: animation = "swim_fast"
	var state = {"animation": animation, "move_x": move * facing, "swim": Vector2(move * facing, vertical), "ceiling": ROOM_HEIGHT / CharacterRig.PX, "propel": _propel,
		"aim_swim": aiming and flooded,
		"hold": hold, "cmd": _cmd, "aim_target": w_to_p(aim_target) - _ground(), "speed": speed.walk, "swim_speed": speed.swim}
	var here = character_x()
	var was_water = r.in_water
	r.advance(dt, state)
	if r.in_water != was_water:
		_anchor_p = r.ground_offset(); _anchor_w = here
	if r.shifted != _shifted:
		_anchor_p -= (r.shifted - _shifted) * CharacterRig.PX; _shifted = r.shifted
	_update_water(dt)
	_update_room(dt)
	_edit_flash = maxf(_edit_flash - dt * 1.4, 0.0)
	_update_sound(r, animation)
	var fx = effects()
	fx.underwater = flooded
	fx.ceiling = ROOM_HEIGHT
	fx.wall_x = INF
	_update_dummy(dt)
	fx.target = room if room_on else (dummy if dummy_on and dummy_rig != null else null)
	if dummy.names.is_empty() and p._catalog() and p._catalog().is_loaded: dummy.names = p._catalog().affliction_names
	fx.update(dt)
	for blast in fx.impulses:
		var reached = r.apply_explosion(w_to_p(blast.pos), blast.range, blast.force, blast.falloff)
		if blast.stun > 0.0 and reached > 0.0: r.stun(blast.stun * reached)
		if room_on: room.apply_explosion(blast.pos, blast.range, blast.get("structuredamage", 0.0), blast.get("itemdamage", 0.0), fx.audio if fx.sound_on else null, p.ui.game_folder())
		if dummy_on and dummy_rig:
			var hit = dummy_rig.apply_explosion(w_to_dummy(blast.pos), blast.range, blast.force, blast.falloff)
			if blast.stun > 0.0 and hit > 0.0: dummy_rig.stun(blast.stun * hit)
			dummy.apply_explosion(blast)
	fx.impulses.clear()
	dummy.update(dt)
	_time += dt
	_update_open_inventory(dt)
	_update_thrown()
	_update_world_items(dt)
	var target = Vector2(character_x(), ROOM_HEIGHT * 0.45) + camera_offset
	_camera = _camera.lerp(target, 1.0 - exp(-dt * 8.0))

func _hold() -> Dictionary:
	var inst = inventory.held_item()
	return p.hold_data(inst.data) if inst else {}

# ---------- предмет в руках ----------

func _update_controls(dt: float) -> Dictionary:
	var inst = inventory.held_item()
	if inst != _controls_inst: _controls_inst = inst; _reset_weapon_state()
	if inst == null: return {}
	var item = inst.data
	var hold = p.hold_data(item)
	if hold.is_empty(): return {}
	_reload = maxf(_reload - dt, 0.0)
	var r = rig()
	var stunned = r.stun_time > 0.0
	var mouse_on_hud = _hud_rect.has_point(_mouse)
	var aim_key = aim_down and not stunned
	var use_key = use_down and not stunned and not mouse_on_hud and _drag == null
	var hold_cmd = {"item_pos": hold.hold_pos / CharacterRig.PX, "aim": false, "hold_angle": deg_to_rad(hold.hold_angle)}
	var kind = p.use_kind(item)
	if kind == "swing": return _melee(inst, hold, dt, aim_key, use_key, hold_cmd)
	if kind == "throw": return _throwable(inst, hold, dt, aim_key, use_key, hold_cmd)
	var can_use = use_key and (aim_key or not p.needs_aim(item)) and not r.item.is_empty()
	_update_propulsion(inst, item, can_use, dt)
	if kind == "fire":
		var gun = p._component(item, "RangedWeapon")
		var charge_time = _f(gun, "maxchargetime", 0.0)
		var trying = can_use and _reload <= 0.0 and _has_required(inst, gun)
		_charge = clampf(_charge + (dt if trying else -dt), 0.0, charge_time)
		_update_charge_sound(gun, trying and charge_time > 0.0, _charge / charge_time if charge_time > 0.0 else 0.0)
		if can_use and _reload <= 0.0 and not _has_required(inst, gun): out_of_ammo = true
		if trying and _charge >= charge_time:
			_fire(inst, hold, gun)
			_charge = 0.0
	elif kind == "consume":
		_use_repeat = maxf(_use_repeat - dt, 0.0)
		if can_use and _use_repeat <= 0.0:
			# В игре OnUse срабатывает каждый кадр, пока кнопка нажата; здесь — пачкой раз в 0.3 с
			_use_repeat = USE_REPEAT
			effects().trigger(item, ["onuse"], _item_w(), _item_rot_w(), p._use_component(item))
			_apply_item_effects(inst, {})
	if aim_key and hold.aim_pos != Vector2.ZERO:
		return {"item_pos": hold.aim_pos / CharacterRig.PX, "aim": true, "hold_angle": deg_to_rad(hold.hold_angle),
			"relative": deg_to_rad(hold.aim_angle), "aimable": ItemPreview._attr(hold.comp, "aimable", "true").to_lower() != "false"}
	return hold_cmd

# Покачивание предмета в руках, как Holdable.UpdateSwingPos: swingamount (px) × шум Перлина по swingspeed;
# качается всегда (swingwhenholding), когда целятся (swingwhenaiming) или когда стреляют, целясь (swingwhenusing)
var _swing_state := 0.0

func _apply_swing(cmd: Dictionary, dt: float) -> Dictionary:
	if cmd.is_empty() or not cmd.has("item_pos"): return cmd
	var inst = inventory.held_item()
	if inst == null: return cmd
	var hold = p.hold_data(inst.data)
	if hold.is_empty() or not hold.has("comp"): return cmd
	var comp: CustomComponent = hold.comp
	var amount = ItemPreview._parse_vec(ItemPreview._attr(comp, "swingamount", "0,0"))
	if amount == Vector2.ZERO or rig().stun_time > 0.0: return cmd
	_swing_state = fmod(_swing_state + dt, 1.0)
	var flag = func(key): return ItemPreview._attr(comp, key, "false").to_lower() == "true"
	if not (flag.call("swingwhenholding") or (flag.call("swingwhenaiming") and aim_down) or (flag.call("swingwhenusing") and aim_down and use_down)): return cmd
	var t = _swing_state * _f(comp, "swingspeed", 0.0) * 0.1
	var swing = amount * Vector2(_noise.get_noise_2d(t, t) * 0.5, _noise.get_noise_2d(t + 0.5, t + 0.5) * 0.5)
	var out = cmd.duplicate(); out.item_pos += swing / CharacterRig.PX
	return out

# Propulsion (скутер): пока им пользуются — тянет персонажа туда, куда целишься (в воде, если usablein="water"),
# с пузырями (particles); нужна батарея (RequiredItems). Сила 150 у скутера игры — около 3 м/с
func _update_propulsion(inst: ItemInstance, item: ItemData, can_use: bool, dt: float) -> void:
	_propel = Vector2.ZERO
	var prop = p._component(item, "Propulsion")
	if prop == null or not can_use: return
	var usable = ItemPreview._attr(prop, "usablein", "both").to_lower()
	if (usable == "water" and not flooded) or (usable == "air" and flooded): return
	if not _has_required(inst, prop): out_of_ammo = true; return
	var force = _f(prop, "force", 0.0)
	if force <= 0.0: return
	var dir = (aim_target - _item_w()).normalized()
	_propel = Vector2(dir.x * facing, dir.y) * force / 50.0
	_bubble_emit -= dt
	var particle = ItemPreview._attr(prop, "particles", "")
	if particle != "" and _bubble_emit <= 0.0:
		_bubble_emit = 0.12
		effects().emit({"particle": particle, "particleamount": "2", "anglemin": "0", "anglemax": "360", "velocitymin": "10", "velocitymax": "40"}, _item_w() - dir * 30.0, 0.0)

func _f(comp: CustomComponent, key: String, fallback: float) -> float:
	return ItemPreview._attr(comp, key, str(fallback)).to_float() if comp else fallback

func _item_w() -> Vector2:
	return p_to_w(rig().item.pos + _ground())

func _item_rot_w() -> float:
	return angle_to_w(rig().item.rot)

func _barrel_w(hold: Dictionary) -> Vector2:
	return p_to_w(rig().item.pos + _ground() + (hold.barrel * hold.scale).rotated(rig().item.rot))

# RequiredItems type="Contained": нужный предмет внутри, и не сломанный (пустой магазин не считается)
func _has_required(inst: ItemInstance, gun: CustomComponent) -> bool:
	var needed = []
	for sub in gun.subcomponents:
		if sub.component_name.to_lower() in ["requireditem", "requireditems"] and ItemPreview._attr(sub, "type").to_lower() == "contained": needed.append(sub)
	for rule in needed:
		var ids = ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"])
		var ok = false
		for c in inst.contained():
			if c.is_broken(): continue
			if ItemPreview._item_names(c.data).any(func(n): return n in ids): ok = true; break
		if not ok: return false
	return true

# Как RangedWeapon.FindProjectile(triggerOnUseOnContainers): снаряд среди содержимого оружия или в магазине внутри;
# магазину достаётся его OnUse (condition −1, новый патрон через SpawnItem)
func _find_projectile(weapon: ItemInstance, used: Array) -> ItemInstance:
	for c in weapon.contained():
		if p._component(c.data, "Projectile"):
			weapon.remove(c)
			return c
	for container in weapon.contained():
		for inner in container.contained():
			if p._component(inner.data, "Projectile"):
				container.remove(inner)
				if container not in used:
					used.append(container)
					_apply_on_use(container)
				return inner
	return null

# Выстрел (RangedWeapon.Use): projectilecount снарядов с разбросом, эффекты OnUse оружия, вспышка у ствола
func _fire(inst: ItemInstance, hold: Dictionary, gun: CustomComponent) -> void:
	out_of_ammo = false
	var used = []
	var shots = []
	for i in maxi(int(_f(gun, "projectilecount", 1.0)), 1):
		var projectile = _find_projectile(inst, used)
		if projectile: shots.append(projectile)
	if inst.comps.is_empty():
		var ammo = p.find_ammo(inst.data)
		if ammo: shots.append(ItemInstance.new(ammo, false))
	_reload = _f(gun, "reload", 1.0)
	var need = _f(gun, "reloadskillrequirement", 0.0)
	if need > 0.0 and _f(gun, "reloadnoskill", 1.0) > _reload and skill_level("weapons") < need:
		_reload = lerpf(_reload, _f(gun, "reloadnoskill", 1.0), clampf(1.0 - skill_level("weapons") / need, 0.0, 1.0))
	var barrel = _barrel_w(hold)
	var angle = _item_rot_w()
	effects().trigger(inst.data, ["onuse"], _item_w(), angle, gun)
	effects().emit_children(gun, barrel, angle)
	# Неудача (квадрат 1 − DegreeOfSuccess) — эффекты OnFailure, как в RangedWeapon.Use
	if failure(gun) > randf(): _apply_character_effects(EffectsSim.status_effects_of(gun, ["onfailure"]))
	for projectile in shots: _launch(projectile, barrel, angle + p.weapon_spread(inst.data, failure(gun)) * randf_range(-1.0, 1.0), gun)
	_apply_item_effects(inst, {"barrel": barrel, "angle": angle, "gun": gun, "used": used})
	_stop_charge_sound()

func _launch(projectile: ItemInstance, pos: Vector2, angle: float, gun: CustomComponent) -> void:
	effects().launch_projectile(projectile.data, p._sprite_info(p._main_sprite(projectile.data), projectile.data), pos, angle,
		_f(gun, "launchimpulse", 0.0) if gun else 0.0, _f(gun, "weapondamagemodifier", 1.0) if gun else 1.0)

# Эффекты OnUse предмета, которые меняют вещи, а не картинку: condition и SpawnItem у самого предмета (target This),
# <Use/> на содержимое (target Contained) — патроны вылетают, магазин срабатывает, оглушение того, кто держит (target Character)
func _apply_item_effects(inst: ItemInstance, shot: Dictionary) -> void:
	for effect in EffectsSim.status_effects(inst.data, ["onuse"]):
		var a = EffectsSim._lower(effect)
		var target = (a.get("target", "") + "," + a.get("targettype", "")).to_lower()
		if "contained" in target and effect.subcomponents.any(func(s): return s.component_name.to_lower() == "use"):
			for c in inst.contained():
				if p._component(c.data, "Projectile") and not shot.is_empty():
					inst.remove(c)
					_launch(c, shot.barrel, shot.angle + p.weapon_spread(inst.data, failure(shot.gun)) * randf_range(-1.0, 1.0), shot.gun)
				elif c not in shot.get("used", []):
					_apply_on_use(c)
		if "this" in target: _change_self(inst, effect, a)
		if "character" in target: _apply_character_effects([effect])

# Эффекты на того, кто держит (target Character): оглушение, если выполнены <Conditional> (навыки и т. п.)
func _apply_character_effects(effects_list: Array) -> void:
	for effect in effects_list:
		var a = EffectsSim._lower(effect)
		if not (a.get("target", "") + "," + a.get("targettype", "")).to_lower().contains("character"): continue
		if not conditions_met(effect): continue
		for sub in effect.subcomponents:
			var s = EffectsSim._lower(sub)
			if sub.component_name.to_lower() == "affliction" and s.get("identifier", "").to_lower() == "stun":
				rig().stun(s.get("strength", s.get("amount", "0")).to_float())

# ---------- что дают предметы в руках и на теле ----------

# Скорость, как Character.SpeedMultiplier в игре: SpeedMultiplier из эффектов на персонажа (в руках — Always/OnActive,
# надетое — OnWearing/Always его <Wearable>), самое большое ускорение минус самое сильное замедление; и StatValue надетого
# (WalkingSpeed, SwimmingSpeed: +доля). Скорость не бывает меньше нуля
func speed_stats() -> Dictionary:
	var faster = 1.0
	var slower = 1.0
	var walk_stat = 0.0
	var swim_stat = 0.0
	var sources = []
	var held = inventory.held_item()
	if held: sources.append([held, ["always", "onactive"], "held"])
	for inst in inventory.worn():
		if inst != held: sources.append([inst, ["onwearing", "always"], "worn"])
	for src in sources:
		var inst: ItemInstance = src[0]
		var effects_list = []
		if src[2] == "held": effects_list = EffectsSim.status_effects(inst.data, src[1])
		else:
			for comp in inst.data.custom_components:
				if comp.component_name == "Wearable": effects_list += EffectsSim.status_effects_of(comp, src[1])
		for effect in effects_list:
			var a = EffectsSim._lower(effect)
			if not a.has("speedmultiplier") or not (a.get("target", "") + "," + a.get("targettype", "")).to_lower().contains("character"): continue
			if not conditions_met(effect, inst, src[2]): continue
			var value = a.speedmultiplier.to_float()
			if value < 1.0: slower = minf(slower, value)
			else: faster = maxf(faster, value)
		if src[2] != "worn": continue
		for comp in inst.data.custom_components:
			if comp.component_name != "Wearable": continue
			for sub in comp.subcomponents:
				if sub.component_name.to_lower() != "statvalue": continue
				var s = EffectsSim._lower(sub)
				match s.get("stattype", "").to_lower():
					"walkingspeed": walk_stat += s.get("value", "0").to_float()
					"swimmingspeed": swim_stat += s.get("value", "0").to_float()
	var multiplier = maxf(faster - (1.0 - slower), 0.0)
	return {"multiplier": multiplier, "walk": maxf(multiplier * (1.0 + walk_stat), 0.0), "swim": maxf(multiplier * (1.0 + swim_stat), 0.0)}

# Есть ли у предмета питание (Voltage): от батареи внутри, эффекта с Voltage или топлива в слоте
func has_power(inst: ItemInstance, context: String) -> bool:
	for effect in EffectsSim.status_effects(inst.data, ["onwearing", "always", "onactive"]):
		var a = EffectsSim._lower(effect)
		if a.get("voltage", "0").to_float() <= 0.0 or a.has("speedmultiplier"): continue
		var type = a.get("type", "").to_lower()
		if type == "always" or (type == "onwearing" and context == "worn") or (type == "onactive" and context == "held"): return true
	for ci in inst.comps.size():
		for g in ItemPreview.slot_groups(inst.comps[ci]):
			for rule in g.rules:
				if not EffectsSim.status_effects_of(rule, ["oncontaining"]).any(func(e): return EffectsSim._lower(e).get("voltage", "0").to_float() > 0.0): continue
				for c in inst.contained():
					if not c.is_broken() and ItemPreview.match_rule([rule], c.data)[0]: return true
	for c in inst.contained():
		if c.is_broken(): continue
		if p._component(c.data, "PowerContainer") or ItemPreview._item_names(c.data).any(func(n): return "battery" in n): return true
	return false

# ---------- навыки и условия ----------

# Навык персонажа: с «Max skills» — 100, без — 0
func skill_level(_identifier: String) -> float:
	return 0.0 if low_skill else 100.0

# ItemComponent.DegreeOfSuccess: 0.5 — навыки ровно как в <RequiredSkill>, 1 — на 100 выше, 0 — на 100 ниже
func degree_of_success(comp: CustomComponent) -> float:
	if comp == null: return 1.0
	var total = 0.0
	var count = 0
	for sub in comp.subcomponents:
		if sub.component_name.to_lower() != "requiredskill": continue
		var s = EffectsSim._lower(sub)
		total += skill_level(s.get("identifier", "")) - s.get("level", "0").to_float()
		count += 1
	return 1.0 if count == 0 else (total / count + 100.0) / 200.0

# Доля неудачи: (1 − DegreeOfSuccess)², от неё разброс и шанс OnFailure
func failure(comp: CustomComponent) -> float:
	var f = clampf(1.0 - degree_of_success(comp), 0.0, 1.0)
	return f * f

# <Conditional> эффекта на персонажа (PropertyConditional): skillrequirement="true" — навыки, иначе свойство или
# сила недуга (нет такого — 0). comparison="and" — все, по умолчанию хватит одного
func conditions_met(effect: CustomComponent, inst: ItemInstance = null, context := "held") -> bool:
	var results = []
	for sub in effect.subcomponents:
		if sub.component_name.to_lower() != "conditional": continue
		var s = EffectsSim._lower(sub)
		var skill = s.get("skillrequirement", "false") == "true"
		for key in s:
			if key in ["skillrequirement", "targettype", "targetitemcomponent", "targetcontaineditem", "targetself", "targetgrandparent", "targetslot", "comparison", "targetcontainer"]: continue
			results.append(_compare(skill_level(key) if skill else _condition_value(key, inst, context), s[key]))
	if results.is_empty(): return true
	var all = EffectsSim._lower(effect).get("comparison", EffectsSim._lower(effect).get("conditionalcomparison", "or")).to_lower() == "and"
	return not (false in results) if all else (true in results)

# Значение для <Conditional>: свойства предмета (Voltage, Condition) и персонажа; чего не знаем — 0, как недуг без силы
func _condition_value(key: String, inst: ItemInstance, context: String) -> float:
	match key:
		"stun": return rig().stun_time
		"voltage": return 1.0 if inst and has_power(inst, context) else 0.0
		"condition": return inst.condition if inst else 100.0
		"needsair", "canspeak", "isconscious", "ishuman": return 1.0
		"inwater", "isinwater": return 1.0 if flooded else 0.0
	return 0.0

static func _compare(value: float, condition: String) -> bool:
	var text = condition.strip_edges().to_lower()
	if text in ["true", "false"]: return (value != 0.0) == (text == "true")
	var parts = condition.strip_edges().split(" ", false)
	var op = parts[0].to_lower() if parts.size() > 1 else "eq"
	var target = (parts[1] if parts.size() > 1 else parts[0] if not parts.is_empty() else "0").to_float()
	match op:
		"lt", "<": return value < target
		"lte", "<=": return value <= target
		"gt", ">": return value > target
		"gte", ">=": return value >= target
		"neq", "!=", "ne": return not is_equal_approx(value, target)
	return is_equal_approx(value, target)

# OnUse предмета на нём самом (магазин): condition и SpawnItem; сломанному — не срабатывает (как в игре)
func _apply_on_use(inst: ItemInstance) -> void:
	for effect in EffectsSim.status_effects(inst.data, ["onuse"]):
		var a = EffectsSim._lower(effect)
		var target = (a.get("target", "") + "," + a.get("targettype", "")).to_lower()
		if "this" in target or target == ",": _change_self(inst, effect, a)

func _change_self(inst: ItemInstance, effect: CustomComponent, a: Dictionary) -> void:
	if inst.is_broken() and a.get("allowwhenbroken", "false") != "true": return
	if a.has("condition"): inst.change_condition(a.condition.to_float(), a.get("setvalue", "false") == "true")
	for sub in effect.subcomponents:
		var s = EffectsSim._lower(sub)
		if sub.component_name.to_lower() == "spawnitem" and s.get("spawnposition", "").to_lower() in ["thisinventory", "sameinventory"]:
			for id in s.get("identifiers", s.get("identifier", "")).split(",", false):
				inst.spawn_inside(id.strip_edges(), maxi(s.get("count", "1").to_int(), 1))

# Звук набора заряда (<ChargeSound>): играет по кругу, высота растёт от 0.5 до 1.5 (ChargeSoundWindupPitchSlide)
func _update_charge_sound(gun: CustomComponent, charging: bool, ratio: float) -> void:
	if not charging or not effects().sound_on: _stop_charge_sound(); return
	var file = ""
	for sub in gun.subcomponents:
		if sub.component_name.to_lower() == "chargesound": file = ItemPreview._attr(sub, "file")
	if file == "": return
	if _charge_player == null or _charge_file != file:
		_stop_charge_sound()
		var stream = p.ui.load_audio_stream(file)
		if stream == null: return
		if stream is AudioStreamOggVorbis: stream.loop = true
		_charge_player = AudioStreamPlayer.new(); _charge_player.stream = stream
		_charge_player.bus = GameSound.MUFFLED_BUS if flooded else GameSound.BUS
		p.add_child(_charge_player); _charge_player.play(); _charge_file = file
	var slide = ItemPreview._parse_vec(ItemPreview._attr(gun, "chargesoundwinduppitchslide", "0.5,1.5"), Vector2(0.5, 1.5))
	_charge_player.pitch_scale = clampf(lerpf(slide.x, slide.y, ratio), 0.25, 4.0)

func _stop_charge_sound() -> void:
	if _charge_player: _charge_player.queue_free()
	_charge_player = null; _charge_file = ""

func charge_playing() -> bool:
	return _charge_player != null

# Удар (MeleeWeapon): прицеливаясь, оружие заносится (hitPos до 45°), по левой кнопке — рывок тела и взмах до −180°
func _melee(inst: ItemInstance, hold: Dictionary, dt: float, aim_key: bool, use_key: bool, hold_cmd: Dictionary) -> Dictionary:
	var weapon = p._component(inst.data, "MeleeWeapon")
	var hold_angle = deg_to_rad(hold.hold_angle)
	var swing = ItemPreview._attr(weapon, "swing", "true").to_lower() != "false"
	if _hitting:
		_hit_pos -= dt * 15.0
		if _hit_pos < 0.0 and not _melee_hit_done:
			_melee_hit_done = true
			_melee_hit_dummy(inst.data, weapon)
			_melee_hit_room(inst.data, weapon)
		if _hit_pos < -PI: _hitting = false
		if not swing: return hold_cmd
		return {"item_pos": ItemPreview._parse_vec(ItemPreview._attr(weapon, "swingpos", "2,0"), Vector2(2, 0)), "aim": false, "hold_angle": _hit_pos, "relative": hold_angle}
	var require_aim = p.needs_aim(inst.data)
	var cmd = hold_cmd
	if require_aim and aim_key and _reload <= 0.0:
		_hit_pos = minf(_hit_pos + dt * 3.0, PI / 4.0)
		cmd = {"item_pos": hold.aim_pos / CharacterRig.PX, "aim": false, "hold_angle": _hit_pos, "relative": hold_angle + _hit_pos + deg_to_rad(hold.aim_angle)}
	else: _hit_pos = 0.0
	if use_key and _reload <= 0.0 and (aim_key or not require_aim) and not (require_aim and _hit_pos < PI / 4.0) and not rig().item.is_empty():
		_reload = _f(weapon, "reload", 0.5)
		_hitting = true; _melee_hit_done = false
		if swing: rig().lunge(ItemPreview._parse_vec(ItemPreview._attr(weapon, "swingforce", "3,-1"), Vector2(3, -1)))
		effects().trigger(inst.data, ["onuse"], _item_w(), _item_rot_w(), weapon)
	return cmd

# Удар достаёт до мешка, если тот ближе длины руки и оружия; урон — <Attack> оружия
func _melee_hit_dummy(item: ItemData, weapon: CustomComponent) -> void:
	if not dummy_on: return
	var info = p._sprite_info(p._main_sprite(item), item)
	var reach = 70.0 + (info.region.size.x * info.scale if not info.is_empty() else 40.0)
	var shoulder = p_to_w(rig().shoulder_px() + _ground())
	var body = dummy.rect()
	var edge = body.position.x if facing > 0.0 else body.end.x
	var gap = edge - shoulder.x
	if signf(gap) != facing or absf(gap) > reach: return
	var attack = null
	for sub in weapon.subcomponents:
		if sub.component_name.to_lower() == "attack": attack = sub
	dummy.apply(DummyTarget.afflictions_of(attack), 1.0, Vector2(edge, clampf(shoulder.y, body.position.y, body.end.y)), 4.0 * facing)

# Бросок (Throwable): прицеливаясь, предмет поднимается (угол от −90° до 90°), левая кнопка — довести замах и бросить
# вперёд (угол падает до 0); летит к курсору со скоростью throwforce × 3 м/с, вниз — слабее. При броске — OnSecondaryUse
func _throwable(inst: ItemInstance, hold: Dictionary, dt: float, aim_key: bool, use_key: bool, hold_cmd: Dictionary) -> Dictionary:
	var aim_pos = hold.aim_pos / CharacterRig.PX
	if _throw_state != 2:
		if aim_key:
			if use_key: _throw_state = 1
		elif _throw_state != 1: _throw_angle = -PI / 2.0
		if aim_key or _throw_state == 1:
			_throw_angle = minf(_throw_angle + dt * 8.0, PI / 2.0)
			if _throw_angle >= PI / 2.0 and _throw_state == 1: _throw_state = 2
			return {"item_pos": aim_pos, "aim": false, "hold_angle": _throw_angle}
		_throw_angle = -PI / 2.0
		return hold_cmd
	_throw_angle = wrapf(_throw_angle - dt * 15.0, -PI, PI)
	if _throw_angle >= 0.0: return {"item_pos": aim_pos, "aim": false, "hold_angle": _throw_angle}
	_throw_state = 0; _throw_angle = -PI / 2.0
	if rig().item.is_empty(): return hold_cmd
	var body = p_to_w(rig().transforms()["Torso"].pos + _ground())
	var direction = (aim_target - body).normalized()
	if direction == Vector2.ZERO: direction = Vector2.UP
	var force = _f(p._component(inst.data, "Throwable"), "throwforce", 1.0)
	if -direction.y > 0.0: force *= 1.0 - (-direction.y) * 0.7
	var velocity = (direction * force * 3.0).limit_length(CharacterRig.MAX_BODY_SPEED) * CharacterRig.PX
	inventory.remove(inst)
	var fx = effects()
	fx.throw_item(inst.data, p._sprite_info(p._main_sprite(inst.data), inst.data), _item_w(), velocity, _item_rot_w(), inst)
	var push = w_to_p(body + direction) - w_to_p(body)
	rig().push("Head", push * 10.0); rig().push("Torso", push * 10.0)
	fx.trigger_following(inst.data, ["onsecondaryuse"], fx.thrown.back())
	# Граната: OnActive тратит condition, при поломке срабатывает OnBroken (взрыв) — там, где она лежит
	var fuse = EffectsSim.fuse_time(inst.data)
	if fuse > 0.0:
		fx.trigger_following(inst.data, ["onbroken"], fx.thrown.back(), fuse)
		fx.thrown.back()["fuse"] = true
	return {}

# Брошенное без запала, упав, остаётся лежать — его можно подобрать
func _update_thrown() -> void:
	var fx = effects()
	for t in fx.thrown.duplicate():
		if t.get("inst") == null or t.get("fuse", false): continue
		if t.hit and t.vel.length() < 20.0:
			fx.thrown.erase(t)
			world_items.append({"inst": t.inst, "pos": t.pos, "vel": Vector2.ZERO})

# ---------- предметы на полу ----------

func _drop_to_world(inst: ItemInstance) -> void:
	var body = p_to_w(rig().transforms()["Torso"].pos + _ground()) if rig() and not rig().bodies.is_empty() else Vector2(character_x(), 100)
	world_items.append({"inst": inst, "pos": body + Vector2(30 * facing, 0), "vel": Vector2(150 * facing, 50)})

# Предмет, брошенный из Library: на инвентарь — в инвентарь, на сцену — на пол в этом месте (падает)
func drop_game_item(item: ItemData, screen_pos: Vector2) -> ItemInstance:
	if _hud_rect.has_point(screen_pos): return give(item)
	var inst = ItemInstance.new(item)
	var at = p.to_world(screen_pos)
	world_items.append({"inst": inst, "pos": Vector2(at.x, clampf(at.y, 0.0, ROOM_HEIGHT - 10.0)), "vel": Vector2.ZERO})
	return inst

func _rest_height(item: ItemData) -> float:
	var shape = p.body_shape(item)
	if not shape.is_empty(): return p._body_half_height(shape)
	var info = p._sprite_info(p._main_sprite(item), item)
	return info.region.size.y * info.scale * 0.5 if not info.is_empty() else 10.0

func _update_world_items(dt: float) -> void:
	for w in world_items:
		var rest = _rest_height(w.inst.data)
		if w.pos.y > rest or w.vel.y > 0.0:
			w.vel.y -= EffectsSim.GRAVITY * dt * (0.15 if flooded else 1.0)
			w.pos += w.vel * dt
		if w.pos.y <= rest:
			if w.vel.y < -100.0: effects().impact_sound(w.inst.data, w.pos, -w.vel.y)
			w.pos.y = rest; w.vel = Vector2(w.vel.x * 0.7, 0.0)
		w.vel.x *= 1.0 / (1.0 + 3.0 * dt)

func pick_up() -> bool:
	var best = null
	var best_d = PICKUP_RANGE
	for w in world_items:
		var d = absf(w.pos.x - character_x())
		if d < best_d: best = w; best_d = d
	if best == null or not inventory.give(best.inst): return false
	world_items.erase(best)
	_ui_sound("gui_pickitem")
	return true

func _ui_sound(tag: String) -> void:
	if p.audio and effects().sound_on: p.audio.play_ui(tag)

# ---------- ввод ----------

# true — событие обработано песочницей
func input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		_mouse = event.position
		aim_target = p.to_world(event.position)
		if _drag != null and event.position.distance_to(_drag.start) > 5.0: _drag.moved = true
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var k = event.physical_keycode
		if k >= KEY_1 and k <= KEY_9: inventory.toggle_held(k - KEY_1); return true
		if k == KEY_0: inventory.toggle_held(9); return true
		if k == KEY_E:
			if room_on and room.near_switch(character_x()):
				dark = not dark; room.power = not dark
				room.flip_switch_sound(effects().audio if effects().sound_on else null, p.ui.game_folder())
				p.ui._rebuild_preview_options(); p.grab_focus()
			elif room_on and room.near_door(character_x()) and not room.door_broken(): room.toggle_door(effects().audio if effects().sound_on else null, p.ui.game_folder())
			else: pick_up()
			return true
		if k == KEY_I: p.ui.toggle_library("items"); return true
		return k in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE]
	if not (event is InputEventMouseButton): return false
	_mouse = event.position
	aim_target = p.to_world(event.position)
	if event.button_index == MOUSE_BUTTON_LEFT:
		var slot = _slot_at(event.position)
		if event.pressed and slot != null and not _stack_at(slot).is_empty():
			_drag = {"items": _stack_at(slot).duplicate(), "from": slot, "start": event.position, "moved": false}
			return true
		if not event.pressed and _drag != null:
			_finish_drag(slot)
			return true
		if event.pressed and _hud_rect.has_point(event.position): return true
		use_down = event.pressed
		return true
	if event.button_index == MOUSE_BUTTON_RIGHT:
		aim_down = event.pressed
		return true
	return false

func release() -> void:
	aim_down = false; use_down = false; _drag = null
	_stop_charge_sound(); _stop_ambience()

# ---------- звук ----------

# Слушатель — голова персонажа; в воде всё глуше. Шаги — на каждом шаге по полу (HumanoidAnimController:
# когда стопа опускается), звук — от обуви (sound у спрайта надетого на стопу), иначе footstep_metal из ног человека
func _update_sound(r: CharacterRig, animation: String) -> void:
	if p.audio == null: return
	p.audio.enabled = effects().sound_on
	var head = r.transforms().get("Head")
	if head: p.audio.listener = p_to_w(head.pos + _ground())
	p.audio.set_muffled(flooded)
	var step = signf(sin(r.walk_pos))
	if animation in ["walk", "run", "crouch"] and not flooded and step != 0.0 and step != _step_sign and _step_sign != 0.0:
		var foot = r.transforms().get("LeftFoot" if step > 0.0 else "RightFoot")
		var at = p_to_w(foot.pos + _ground()) if foot else Vector2(character_x(), 0)
		p.audio.play_tag(footstep_tag(), at)
	if step != 0.0: _step_sign = step

func footstep_tag() -> String:
	for inst in inventory.worn():
		for comp in inst.data.custom_components:
			if comp.component_name != "Wearable": continue
			for sub in comp.subcomponents:
				if sub.component_name.to_lower() == "sprite" and ItemPreview._attr(sub, "limb").to_lower().ends_with("foot") and ItemPreview._attr(sub, "sound") != "":
					return ItemPreview._attr(sub, "sound")
	return "footstep_metal"

# ---------- отсек подлодки ----------

# Что стоит перед персонажем: никого, манекен или отсек подлодки (дверь, стены, потолок, лампы)
func set_target(kind: String) -> void:
	dummy_on = kind == "dummy"
	room_on = kind == "room"
	if dummy_on: reset_dummy()
	if room_on:
		# В отсек — со светом: лампы горят, выключатель на стене рядом
		dark = false
		room.setup(character_x(), ROOM_HEIGHT)
		room.power = true
	else: flooded = false if room.flood > 0.0 else flooded
	room.flood = 0.0 if not room_on else room.flood

func target_kind() -> String:
	return "room" if room_on else ("dummy" if dummy_on else "none")

func uses_light_map() -> bool:
	return dark or room_on

func light_ambient() -> Color:
	if room_on and room.power: return ROOM_AMBIENT
	return scene_info().dark

func _update_room(dt: float) -> void:
	if not room_on: return
	room.power = not dark
	room.update(dt, effects(), p.ui.game_folder())
	if room.flood >= 0.6 and not flooded: flooded = true; pass

# Удар оружием ближнего боя по двери или стене отсека: точка на длине руки и оружия
func _melee_hit_room(item: ItemData, weapon: CustomComponent) -> void:
	if not room_on: return
	var info = p._sprite_info(p._main_sprite(item), item)
	var reach = 70.0 + (info.region.size.x * info.scale if not info.is_empty() else 40.0)
	var shoulder = p_to_w(rig().shoulder_px() + _ground())
	var at = room.segment_hit(shoulder, shoulder + Vector2(reach * facing, 0))
	if at == null: return
	for sub in weapon.subcomponents:
		if sub.component_name.to_lower() == "attack":
			room.apply_attack(EffectsSim._lower(sub), 1.0, at, effects().audio if effects().sound_on else null, p.ui.game_folder())

# Свой воздух: надето то, что в игре даёт его (OnWearing с UseHullOxygen="false") и в нём есть баллон (или ему контейнер не нужен)
func has_own_air() -> bool:
	for inst in inventory.worn():
		if not _gives_air(inst.data): continue
		var needs_tank = inst.data.custom_components.any(func(c): return c.component_name == "ItemContainer")
		if not needs_tank or not inst.contained().is_empty(): return true
	return false

static func _gives_air(item: ItemData) -> bool:
	for comp in item.custom_components:
		if _air_in(comp): return true
	return false

static func _air_in(comp: CustomComponent) -> bool:
	if comp.component_name.to_lower() == "statuseffect" and ItemPreview._attr(comp, "type").to_lower() == "onwearing" and ItemPreview._attr(comp, "usehulloxygen", "true").to_lower() == "false": return true
	for sub in comp.subcomponents:
		if _air_in(sub): return true
	return false

# ---------- вода ----------

# Течение, пузыри дыхания у головы и звук воды вокруг (WaterAmbienceIn), пока комната затоплена
func _update_water(dt: float) -> void:
	if not flooded: _stop_ambience(); return
	_wave_pos += Vector2(0.01, 0.006) * dt
	_bubble_timer -= dt
	if _bubble_timer <= 0.0:
		_bubble_timer = randf_range(1.2, 3.0)
		var head = rig().transforms().get("Head")
		if head: effects().emit({"particle": "bubbles", "particleamount": str(randi_range(1, 2)), "anglemin": "75", "anglemax": "105", "scalemin": "0.4", "scalemax": "0.7",
			"velocitymin": "20", "velocitymax": "70"}, p_to_w(head.pos + _ground() + Vector2(8, 0)), 0.0)
	if effects().sound_on and p.is_visible_in_tree():
		if _ambience == null:
			var stream = p.ui.load_audio_stream(WATER_AMBIENCE)
			if stream is AudioStreamOggVorbis:
				stream.loop = true
				_ambience = AudioStreamPlayer.new(); _ambience.stream = stream; _ambience.volume_db = linear_to_db(0.4)
				_ambience.bus = GameSound.BUS
				p.add_child(_ambience); _ambience.play()
	else: _stop_ambience()

func _stop_ambience() -> void:
	if _ambience: _ambience.queue_free()
	_ambience = null

func set_water_uniforms(material: ShaderMaterial) -> void:
	if material.get_shader_parameter("bump") == null: material.set_shader_parameter("bump", _texture(WATER_BUMP))
	material.set_shader_parameter("world_origin", p.to_world(Vector2.ZERO))
	material.set_shader_parameter("zoom", p.zoom)
	material.set_shader_parameter("wave_pos", _wave_pos)
	material.set_shader_parameter("surface_y", p.to_screen(Vector2(0, ROOM_HEIGHT)).y)
	material.set_shader_parameter("bottom_y", p.to_screen(Vector2(0, -400.0)).y)

# ---------- инвентарь: где что лежит ----------

func _stack_at(key) -> Array:
	if key is Dictionary: return key.sub.slots[key.ci][key.i]
	return inventory.stack(key)

func _can_put_at(key, inst: ItemInstance) -> bool:
	if key is Dictionary:
		var s: Array = key.sub.slots[key.ci][key.i]
		if inst == key.sub or inst.contains_deep(key.sub) or not key.sub.accepts(key.ci, key.i, inst): return false
		return s.is_empty() or (s[0].identifier() == inst.identifier() and s.size() < key.sub.slot_max(key.ci, key.i, inst))
	return inventory.can_put(key, inst)

# Вынуть предмет оттуда, где он лежит (из инвентаря или из чего-то в нём)
func _detach(inst: ItemInstance) -> void:
	if inventory.remove(inst): return
	for top in _all_items():
		if top.remove(inst): return

func _all_items() -> Array:
	var out = []
	for i in CharacterInventory.ANY_SLOTS: out += inventory.any[i]
	for key in CharacterInventory.PERSONAL: out += inventory.personal[key]
	out += inventory.hands
	var i = 0
	while i < out.size():
		out += out[i].contained(); i += 1
	return out

# Отпустили перетаскиваемое: в слот (к такой же стопке), внутрь предмета в слоте (патрон или магазин — в оружие),
# поменять местами; щелчок без перетаскивания — взять в руки, надеть или зарядить; за пределами инвентаря — на пол
func _finish_drag(slot) -> void:
	var drag = _drag
	_drag = null
	var items: Array = drag.items.filter(func(x): return _stack_at(drag.from).has(x))
	if items.is_empty(): return
	var held = inventory.held_item()
	if not drag.moved:
		_click(drag.from, items[0])
		return
	if slot == null:
		if not _hud_rect.has_point(_mouse):
			for inst in items:
				_detach(inst); _drop_to_world(inst)
		return
	if slot is Dictionary and slot.sub in items: return
	if not (slot is Dictionary) and typeof(slot) == typeof(drag.from) and slot == drag.from: return
	var target: Array = _stack_at(slot)
	_ui_sound("gui_dropitem")
	if not target.is_empty() and target[0].identifier() != items[0].identifier():
		var host: ItemInstance = target[0]
		var loaded = false
		for inst in items:
			if host.can_put(inst):
				_detach(inst); host.try_put(inst); loaded = true
		if loaded: return
		_swap(drag.from, slot, items, target.duplicate())
	else:
		for inst in items:
			if _can_put_at(slot, inst):
				_detach(inst); _stack_at(slot).append(inst)
	if held and held in items and slot is int: inventory.held = slot

func _swap(from, to, a: Array, b: Array) -> void:
	if from is Dictionary or to is Dictionary: return
	if not (inventory.fits(from, b[0]) and inventory.fits(to, a[0])): return
	if b.size() > inventory.slot_max(from, b[0]) or a.size() > inventory.slot_max(to, a[0]): return
	var held = inventory.held_item()
	for inst in a: _detach(inst)
	for inst in b: _detach(inst)
	inventory.stack(from).append_array(b); inventory.stack(to).append_array(a)
	if held in a: inventory.held = to if to is int else -1
	elif held in b: inventory.held = from if from is int else -1

# Щелчок по предмету: в обычном слоте — взять в руки (одежду — надеть, патрон — в оружие в руках); в личном — снять
func _click(key, inst: ItemInstance) -> void:
	var held = inventory.held_item()
	if key is int:
		if held and held != inst and held.can_put(inst):
			_detach(inst); held.try_put(inst); return
		if not CharacterInventory.can_hold(inst.data) and p.is_wearable(inst.data): inventory.wear(inst); return
		inventory.toggle_held(key)
	elif key is String:
		_detach(inst)
		if not inventory.give(inst): _drop_to_world(inst)
	else:
		_detach(inst)
		if not inventory.give(inst): _drop_to_world(inst)

# ---------- рисование ----------

func _texture(path: String) -> Texture2D:
	var full = p.ui.game_folder().path_join(path)
	return p._texture(p.ui._load_image_cached(full)) if FileAccess.file_exists(full) else null

func draw() -> void:
	var r = rig()
	if r == null: p._empty(p.mode_unavailable_reason(ItemPreview.Mode.CHARACTER)); return
	_place_camera()
	for w in world_items:
		var info = p._sprite_info(p._main_sprite(w.inst.data), w.inst.data)
		if not info.is_empty(): p._draw_world_sprite(info, w.pos, 0.0, info.scale, ItemPreview.instance_tint(w.inst))
	if dummy_on: _draw_dummy()
	_draw_character()
	if dummy_on: dummy.draw_popups(p, p.to_screen, 0.0, p._font())
	p._draw_effects_alpha(0.0)

# Камера следует за персонажем (немного выше центра — снизу инвентарь; открытые слоты её не двигают)
func _place_camera() -> void:
	_layout_hud()
	var screen_target = Vector2(p.size.x / 2.0, (p.size.y - _hud_base.size.y) / 2.0)
	p.pan = screen_target - Vector2(_camera.x, -_camera.y) * p.zoom

# Комната — своим слоем под персонажем: над ней вода, а персонаж и предметы — поверх воды, как в игре
func draw_back(canvas: CanvasItem) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, p.size), UIStyle.BG)
	if rig() == null: return
	_place_camera()
	_draw_room(canvas)

# Интерфейс поверх всего (и поверх темноты): строка состояния, прицел, инвентарь
func draw_hud(canvas: CanvasItem) -> void:
	if rig() == null: return
	_c = canvas
	_draw_edit_flash()
	_draw_status()
	_draw_readout()
	_draw_crosshair()
	_draw_hud()

# Табличка урона в углу, пока в руках оружие: за выстрел, в секунду и сколько выстрелов до «упал» у манекена в его броне.
# Пересчитывается при правке (edit_version) или смене оружия
var _readout_key := ""
var _readout := []

func readout() -> Array:
	var held = inventory.held_item()
	if held == null: return []
	var key = "%d|%d|%s" % [held.data.get_instance_id(), p.ui.edit_version, dummy_armor]
	if key == _readout_key: return _readout
	_readout_key = key; _readout = []
	var s = WeaponStats.of(p, held.data)
	if s.kind == "" or s.damage <= 0.0: return _readout
	_readout = [["Per shot", WeaponStats._n(s.damage)], ["Per second", WeaponStats._n(s.dps)]]
	var armor = dummy_armor if DUMMY_ARMORS.has(dummy_armor) and dummy_armor != "item" else "none"
	for row in WeaponStats.kill_rows(p.ui, s):
		if row.key == armor and row.hits > 0:
			_readout.append(["Dummy down in", "%d shot%s" % [row.hits, "" if row.hits == 1 else "s"]])
	return _readout

func _draw_readout() -> void:
	var rows = readout()
	if rows.is_empty(): return
	var font = p._font()
	var x = 12.0; var y = 34.0
	var widths = rows.map(func(r): return maxf(font.get_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11)).x, font.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(20)).x))
	var w = 20.0
	for v in widths: w += v + 18.0
	var h = UIStyle.fs(11) + UIStyle.fs(20) + 16.0
	_c.draw_rect(Rect2(x, y, w, h), Color(UIStyle.BAR, 0.86))
	_c.draw_rect(Rect2(x, y, w, h), UIStyle.INPUT_LINE, false, 1.0)
	var cx = x + 10.0
	for i in rows.size():
		_c.draw_string(font, Vector2(cx, y + 6 + UIStyle.fs(11)), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11), UIStyle.MUTED)
		_c.draw_string(font, Vector2(cx, y + 8 + UIStyle.fs(11) + UIStyle.fs(20)), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(20), UIStyle.TEXT)
		cx += widths[i] + 18.0

func _text(pos: Vector2, text: String, color: Color, font_size := 12) -> void:
	_c.draw_string_outline(p._font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(font_size), 4, Color(0, 0, 0, 0.85))
	_c.draw_string(p._font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(font_size), color)

func _ui_sprite(info: Dictionary, pos: Vector2, scale: float, modulate := Color.WHITE) -> void:
	var region: Rect2 = info.region
	var inside = region.intersection(Rect2(Vector2.ZERO, info.texture.get_size()))
	if not inside.has_area(): return
	_c.draw_set_transform(pos, 0.0, Vector2.ONE * scale)
	_c.draw_texture_rect_region(info.texture, Rect2(-info.origin * region.size + (inside.position - region.position), inside.size), inside, modulate)
	_c.draw_set_transform_matrix(Transform2D.IDENTITY)

func draw_additive(canvas: CanvasItem) -> void:
	effects().draw(canvas, p.to_screen, p.zoom, 0.0, true)

# ---------- свет (LightComponent) ----------

# Свет предмета в руках (вложенный в Holdable — только в руках), надетого (свет спрайтов одежды — за своей частью тела,
# со смещением offset) и лежащего; с powerconsumption — только с питанием
func lights() -> Array:
	var out = []
	var r = rig()
	var g = _ground()
	var held = inventory.held_item()
	if held and not r.item.is_empty():
		for entry in light_components(held.data, "held"):
			if powered(held, entry.light, "held"): out.append(_light(entry.light, r.item.pos + g, r.item.rot, held.data.get_scale()))
		_contained_lights(held, r.item.pos + g, r.item.rot, out)
	var t = r.transforms()
	for inst in inventory.worn():
		for entry in light_components(inst.data, "worn"):
			if not powered(inst, entry.light, "worn"): continue
			var limb = entry.limb if t.has(entry.limb) else "Torso"
			# Надетый свет висит на теле части (WearableSprite.Equip: ParentBody = limb.body): смещение не поворачивается
			# и не отражается вместе с ней (LightComponent: OffsetFromBody = LightOffset × масштаб), направление — как у части
			out.append(_light(entry.light, t[limb].pos + g, t[limb].rot, inst.data.get_scale(), true))
	for w in world_items:
		for entry in light_components(w.inst.data, "dropped"):
			if powered(w.inst, entry.light, "dropped"): out.append(_light(entry.light, w_to_p(w.pos), 0.0, w.inst.data.get_scale()))
	if room_on: out += room.lights(_texture(SubRoom.LIGHT_TEXTURE))
	return out

# Свет предметов внутри (фонарик в слоте Suap): горит, если слот их показывает (hideitems="false"), его правило
# включает их (<Containable setactive="true">) и у них есть питание; светит оттуда, где они нарисованы
func _contained_lights(inst: ItemInstance, base_pos: Vector2, base_rot: float, out: Array) -> void:
	for ci in inst.comps.size():
		var comp: CustomComponent = inst.comps[ci]
		for e in inst.contained_in(ci):
			var c: ItemInstance = e[1]
			var rule = null
			for group in ItemPreview.slot_groups(comp):
				if e[0] >= group.first and e[0] < group.first + group.count: rule = ItemPreview.match_rule(group.rules, c.data)[1]
			if rule == null or ItemPreview._attr(rule, "setactive", "false").to_lower() != "true": continue
			var draws = p.contained_draws(inst.data, comp, [[e[0], c.data]])
			if draws.is_empty(): continue
			for entry in light_components(c.data, "held"):
				if powered(c, entry.light, "held"):
					out.append(_light(entry.light, base_pos + draws[0].pos.rotated(base_rot), base_rot + draws[0].rot, c.data.get_scale()))

# LightComponent предмета для случая: held — в руках, worn — надет, dropped — лежит. [{light, limb}]
static func light_components(item: ItemData, context: String) -> Array:
	var out = []
	for comp in item.custom_components:
		var name = comp.component_name.to_lower()
		if name == "lightcomponent": out.append({"light": comp, "limb": "Torso"})
		elif context == "held" and comp.component_name in ItemPreview.HOLDABLE_TYPES:
			for sub in comp.subcomponents:
				if sub.component_name.to_lower() == "lightcomponent": out.append({"light": sub, "limb": "Torso"})
		elif context == "worn" and name == "wearable":
			for sub in comp.subcomponents:
				if sub.component_name.to_lower() == "lightcomponent": out.append({"light": sub, "limb": "Torso"})
				elif sub.component_name.to_lower() == "sprite":
					for light in sub.subcomponents:
						if light.component_name.to_lower() == "lightcomponent":
							var limb = ItemPreview._attr(sub, "limb", "Torso")
							out.append({"light": light, "limb": limb.substr(0, 1).to_upper() + limb.substr(1)})
	return out

# Горит ли: IsOn, а если свет тратит энергию — внутри исправная батарея или эффект Voltage (OnWearing — пока надето)
func powered(inst: ItemInstance, light: CustomComponent, context: String) -> bool:
	if ItemPreview._attr(light, "ison", "false").to_lower() != "true": return false
	if _f(light, "powerconsumption", 0.0) <= 0.0: return true
	var effects_list = EffectsSim.status_effects_of(light, ["onwearing", "always", "onactive", "onuse"]) + EffectsSim.status_effects(inst.data, ["onwearing", "always", "onactive"])
	for effect in effects_list:
		var a = EffectsSim._lower(effect)
		if a.get("voltage", "0").to_float() <= 0.0: continue
		var type = a.get("type", "").to_lower()
		if type == "always" or (type == "onwearing" and context == "worn") or (type in ["onactive", "onuse"] and context == "held"): return true
	# OnContaining с Voltage у правила слота (топливо в скафандре): питание есть, пока такой предмет внутри
	for ci in inst.comps.size():
		for g in ItemPreview.slot_groups(inst.comps[ci]):
			for rule in g.rules:
				var gives_power = EffectsSim.status_effects_of(rule, ["oncontaining"]).any(func(e): return EffectsSim._lower(e).get("voltage", "0").to_float() > 0.0)
				if not gives_power: continue
				for c in inst.contained():
					if not c.is_broken() and ItemPreview.match_rule([rule], c.data)[0]: return true
	for c in inst.contained():
		if c.is_broken(): continue
		var names = ItemPreview._item_names(c.data)
		if p._component(c.data, "PowerContainer") or names.any(func(n): return "battery" in n): return true
	return false

# Как LightComponent.SetLightSourceTransformProjSpecific: смещение LightOffset × масштаб предмета, повёрнутое с телом
func _light(light: CustomComponent, pos_p: Vector2, rot_p: float, item_scale := 1.0, fixed_offset := false) -> Dictionary:
	var offset = ItemPreview._parse_vec(ItemPreview._attr(light, "lightoffset")) * item_scale
	var at = p_to_w(pos_p) + offset if fixed_offset else p_to_w(pos_p + offset.rotated(rot_p))
	var out = {"pos": at, "rot": rot_p if facing > 0.0 else -rot_p, "flip": facing < 0.0, "range": _f(light, "range", 100.0),
		"color": PropertyForm.parse_color(ItemPreview._attr(light, "lightcolor", "255,255,255,255")), "texture": null}
	var pulse = _f(light, "pulseamount", 0.0)
	var brightness = 1.0 - pulse * (0.5 + 0.5 * sin(_time * TAU * _f(light, "pulsefrequency", 0.0)))
	var flicker = _f(light, "flicker", 0.0)
	var flicker_speed = _f(light, "flickerspeed", 1.0)
	if flicker > 0.0 and flicker_speed > 0.0:
		# LightSource: brightness *= 1 − Perlin(время × flickerspeed) × flicker
		brightness *= 1.0 - (_noise.get_noise_1d(fmod(_time * flicker_speed, 255.0)) * 0.5 + 0.5) * flicker
	var blink = _f(light, "blinkfrequency", 0.0)
	if blink > 0.0 and fmod(_time * blink, 1.0) > 0.5: brightness = 0.0      # мигает: полпериода выключен
	out.color.a *= clampf(brightness, 0.0, 1.0)
	for sub in light.subcomponents:
		if sub.component_name.to_lower() == "lighttexture":
			var tex = p._texture(p.ui._load_image_cached(p.ui._resolve_texture_path(ItemPreview._attr(sub, "texture")) if not ItemPreview._attr(sub, "texture").begins_with("Content/") else p.ui.game_folder().path_join(ItemPreview._attr(sub, "texture"))))
			if tex:
				out.texture = tex
				out.origin = ItemPreview._parse_vec(ItemPreview._attr(sub, "origin", "0.5,0.5"), Vector2(0.5, 0.5))
				out.size = ItemPreview._parse_vec(ItemPreview._attr(sub, "size", "1,1"), Vector2.ONE)
	return out

# Карта освещения (как LightManager в игре): темнота, в которую свет каждого источника добавляется своей текстурой.
# Текстура LightTexture рисуется вокруг своей точки origin, её ширина — 2 × TextureRange (range, увеличенный на сдвиг origin
# от центра); без текстуры — мягкое пятно радиусом range. Повёрнута и отражена вместе с телом, к которому прикреплён свет
func draw_light_map(canvas: CanvasItem) -> void:
	if rig() == null or not uses_light_map(): return
	for light in lights():
		var color: Color = light.color
		var tint = Color(color.r * color.a, color.g * color.a, color.b * color.a)
		if light.texture:
			# Как LightSource.CalculateLightVertices: текстура ложится квадратом 2 × range (× size у LightTexture) в обе
			# стороны, повёрнута по направлению света. GetUV в конце переворачивает V (vert.Y = 1 − vert.Y): текстура стоит
			# прямо, но точка света — на высоте 1 − origin.y от её верха (origin 0.28 → 72 % луча выше точки)
			var tex: Texture2D = light.texture
			var extent = Vector2(2.0 * light.range, 2.0 * light.range) * light.get("size", Vector2.ONE)
			canvas.draw_set_transform(p.to_screen(light.pos), -light.rot, Vector2(-1.0 if light.flip else 1.0, 1.0) * p.zoom)
			canvas.draw_texture_rect(tex, light_texture_rect(light.origin, extent), false, tint)
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		else:
			var r = light.range * p.zoom
			var c = p.to_screen(light.pos)
			canvas.draw_texture_rect(EffectsSim._glow(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, tint)

# Где лежит текстура света вокруг точки света (экран, y вниз): origin.x от левого края, origin.y — от нижнего
static func light_texture_rect(origin: Vector2, extent: Vector2) -> Rect2:
	return Rect2(-Vector2(origin.x, 1.0 - origin.y) * extent, extent)

# Правка подхвачена на лету: кольцо расходится от персонажа и подпись «Updated»
func _draw_edit_flash() -> void:
	if _edit_flash <= 0.0: return
	var head = rig().transforms().get("Head")
	if head == null: return
	var center = p.to_screen(p_to_w(head.pos + _ground()))
	var k = 1.0 - _edit_flash
	_c.draw_arc(center, 20.0 + 60.0 * k, 0, TAU, 48, Color(UIStyle.ACCENT, 0.6 * _edit_flash), 3.0, true)
	_text(center + Vector2(-30, -40 - 12 * k), "Updated", Color(UIStyle.ACCENT, _edit_flash), 12)

func scene_info() -> Dictionary:
	return SCENES.get(scene, SCENES.submarine)

func _draw_room(c: CanvasItem) -> void:
	var left = p.to_world(Vector2.ZERO).x; var right = p.to_world(Vector2(p.size.x, 0)).x
	var info = scene_info()
	var wall = _texture(info.wall)
	var wall_rect: Rect2 = info.rect
	var structure = _texture(STRUCTURE_TEXTURE)
	c.draw_rect(Rect2(Vector2.ZERO, p.size), Color(0.03, 0.04, 0.05))
	if wall:
		var tile = wall_rect.size * 0.5
		var x = floorf(left / tile.x) * tile.x
		while x < right:
			var y = 0.0
			while y < ROOM_HEIGHT:
				var h = minf(tile.y, ROOM_HEIGHT - y)
				var src = Rect2(wall_rect.position + Vector2(0, wall_rect.size.y - h * 2.0), Vector2(wall_rect.size.x, h * 2.0))
				c.draw_texture_rect_region(wall, Rect2(p.to_screen(Vector2(x, y + h)), Vector2(tile.x, h) * p.zoom), src, info.tint)
				y += tile.y
			x += tile.x
	if structure:
		var tile = STRUCTURE_RECT.size * 0.5
		var x = floorf(left / tile.x) * tile.x
		while x < right:
			c.draw_texture_rect_region(structure, Rect2(p.to_screen(Vector2(x, 0)), tile * p.zoom), STRUCTURE_RECT, info.floor)
			c.draw_texture_rect_region(structure, Rect2(p.to_screen(Vector2(x, ROOM_HEIGHT + tile.y)), tile * p.zoom), STRUCTURE_RECT, info.floor)
			x += tile.x

	if room_on: room.draw(c, _texture, p.to_screen, p.zoom, _time)

# Персонаж: части тела и одежда (надетое из инвентаря), предмет в руках и то, что видно внутри него
func _draw_character() -> void:
	var r = rig()
	var wearables = []
	for inst in inventory.worn():
		if not _wear_cache.has(inst): _wear_cache[inst] = p.item_wearables(inst.data)
		wearables += _wear_cache[inst]
	var entries = r.draw_entries(wearables)
	var held = inventory.held_item()
	if held and not r.item.is_empty():
		var info = p._sprite_info(p._main_sprite(held.data), held.data)
		if not info.is_empty():
			var e = info.duplicate(); e.merge({"depth": ItemPreview.HELD_ITEM_DEPTH, "pos": r.item.pos, "rot": r.item.rot, "modulate": ItemPreview.instance_tint(held)})
			entries.append(e)
		for ci in held.comps.size():
			var inside = held.contained_in(ci).map(func(x): return [x[0], x[1].data])
			for d in p.contained_draws(held.data, held.comps[ci], inside):
				var e = d.info.duplicate()
				e.merge({"depth": ItemPreview.HELD_ITEM_DEPTH + (0.0001 if d.behind else -0.0001), "pos": r.item.pos + d.pos.rotated(r.item.rot), "rot": r.item.rot + d.rot,
					"modulate": ItemPreview.sprite_tint(d.item) if d.has("item") else Color.WHITE})
				entries.append(e)
	entries.sort_custom(func(a, b): return a.depth > b.depth)
	var g = _ground()
	for e in entries:
		p._draw_world_sprite(e, p_to_w(e.pos + g), e.rot if facing > 0.0 else -e.rot, e.scale, e.modulate, facing < 0.0)

func _draw_status() -> void:
	var r = rig()
	var held = inventory.held_item()
	var status = ""
	if r.stun_time > 0.0: status = "Stunned: %.1f s" % r.stun_time
	elif out_of_ammo: status = "Empty — drag ammo or a new magazine onto the weapon"
	elif held and _reload > 0.0 and p.use_kind(held.data) in ["fire", "swing"]: status = "Reloading: %.1f s" % _reload
	elif speed.walk < 0.999 and not flooded: status = "Slowed: ×%s speed" % str(snappedf(speed.walk, 0.01))
	elif speed.walk > 1.001 and not flooded: status = "Faster: ×%s speed" % str(snappedf(speed.walk, 0.01))
	elif _charge > 0.0 and held: status = "Charging: %d%%" % roundi(_charge / maxf(_f(p._component(held.data, "RangedWeapon"), "maxchargetime", 1.0), 0.01) * 100.0)
	if room_on and room.hull_breached() and status == "": status = "Hull breach! Water is coming in"
	if status != "": _text(Vector2(10, 20), status, UIStyle.WARN if r.stun_time > 0.0 or out_of_ammo else UIStyle.TEXT_2)
	if room_on: room.draw_labels(func(at, t, col, s): _text(at, t, col, s), p.to_screen, character_x())
	if dummy_on:
		var lines = dummy.summary_lines()
		for i in lines.size():
			var width = p._font().get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12)).x
			_text(Vector2(p.size.x - width - 10, 20 + i * 16), lines[i], UIStyle.TEXT if i == 0 else Color(1.0, 0.6, 0.5), 12)
	var nearest = null
	for w in world_items:
		if absf(w.pos.x - character_x()) < PICKUP_RANGE: nearest = w
	if nearest: _text(p.to_screen(nearest.pos) + Vector2(-30, -24), "[E] " + p._display_name(nearest.inst.data), UIStyle.ACCENT, 12)

# Прицел, как RangedWeapon.DrawHUD: <Crosshair> — по направлению ствола на расстоянии курсора (тусклый при перезарядке),
# <CrosshairPointer> — у курсора, его размер — разброс на этом расстоянии
func _draw_crosshair() -> void:
	var held = inventory.held_item()
	var r = rig()
	if held == null or not aim_down or r.item.is_empty() or r.stun_time > 0.0: return
	var sprites = p.crosshair_sprites(held.data)
	if sprites.is_empty(): return
	var gun = p._component(held.data, "RangedWeapon")
	var hold = p.hold_data(held.data)
	var barrel = p.to_screen(_barrel_w(hold))
	var angle = _item_rot_w()
	var cross_pos = (barrel + Vector2(cos(angle), -sin(angle)) * barrel.distance_to(_mouse)).clamp(Vector2.ZERO, p.size)
	var pointer_scale = p.zoom
	if sprites.has("crosshair"):
		var cross: Dictionary = sprites.crosshair
		var spread = p.weapon_spread(held.data, failure(p._component(held.data, "RangedWeapon")))
		var at_range = sin(spread) * barrel.distance_to(cross_pos)
		pointer_scale = clampf(at_range / minf(cross.region.size.x, cross.region.size.y), 0.1, 10.0)
		_ui_sprite(cross, cross_pos, p.zoom * _f(gun, "crosshairscale", 1.0), Color.WHITE if _reload <= 0.0 else Color(1, 1, 1, 0.2))
	if sprites.has("crosshairpointer"): _ui_sprite(sprites.crosshairpointer, _mouse, pointer_scale)

func wants_hidden_cursor() -> bool:
	var held = inventory.held_item()
	return held != null and aim_down and not _hud_rect.has_point(_mouse) and not p.crosshair_sprites(held.data).is_empty()

# ---------- инвентарь на экране (как CharacterInventory, Layout.Default) ----------

# Обычные слоты в ряд по центру снизу, рядом слот рук, личные — справа; если не влезает — личные строкой выше.
# Над наведённым предметом — его вложенный инвентарь, как Inventory.UpdateSubInventory: столбцов √(слотов) (не больше
# slotsperrow), ряды идут вверх, между рядами место для полосок
func _layout_hud() -> void:
	_slot_rects.clear()
	var spacing = 5.0
	var count = CharacterInventory.ANY_SLOTS + 1 + CharacterInventory.PERSONAL.size()
	var one_row = (count * 65.0 + 30.0) <= p.size.x - 20.0
	var per_row = count if one_row else CharacterInventory.ANY_SLOTS + 1
	var s = clampf((p.size.x - 20.0 - (per_row - 1) * spacing - (30.0 if one_row else 0.0)) / per_row, 26.0, 60.0)
	var bottom = p.size.y - 22.0
	var any_width = (CharacterInventory.ANY_SLOTS + 1) * (s + spacing) - spacing
	var y = bottom - s
	var x = (p.size.x - (count * (s + spacing) + 30.0)) / 2.0 if one_row else (p.size.x - any_width) / 2.0
	for i in CharacterInventory.ANY_SLOTS:
		_slot_rects.append({"key": i, "rect": Rect2(x + i * (s + spacing), y, s, s)})
	_slot_rects.append({"key": "Hands", "rect": Rect2(x + CharacterInventory.ANY_SLOTS * (s + spacing), y, s, s)})
	var px = x + any_width + 30.0 if one_row else p.size.x - 10.0 - CharacterInventory.PERSONAL.size() * (s + spacing) + spacing
	var py = y if one_row else y - s - spacing - 22.0
	for j in CharacterInventory.PERSONAL.size():
		_slot_rects.append({"key": CharacterInventory.PERSONAL[CharacterInventory.PERSONAL.size() - 1 - j], "rect": Rect2(px + j * (s + spacing), py, s, s)})
	_hud_rect = Rect2(0, minf(py, y) - 8.0, p.size.x, p.size.y - minf(py, y) + 8.0)
	_hud_base = _hud_rect
	if _open_key == null or _stack_at(_open_key).is_empty(): return
	var host: ItemInstance = _stack_at(_open_key)[0]
	var ci = _drawn_container(host)
	if ci < 0: return
	var base: Rect2 = _rect_of(_open_key)
	var capacity = host.slots[ci].size()
	var columns = clampi(int(floor(sqrt(float(capacity)))), 1, maxi(ItemPreview._attr(host.comps[ci], "slotsperrow", "5").to_int(), 1))
	var gap = Vector2(10.0, 22.0) * (s / 60.0)
	var width = columns * s + (columns - 1) * gap.x
	var start_x = clampf(base.get_center().x - width / 2.0, 10.0, p.size.x - width - 10.0)
	var start_y = base.position.y - s - 35.0 * (s / 60.0)
	for i in capacity:
		var rect = Rect2(start_x + (i % columns) * (s + gap.x), start_y - (i / columns) * (s + gap.y), s, s)
		_slot_rects.append({"key": {"sub": host, "ci": ci, "i": i}, "rect": rect})
		_hud_rect = _hud_rect.merge(rect.grow(12))

func _rect_of(key) -> Rect2:
	for e in _slot_rects:
		if typeof(e.key) == typeof(key) and e.key == key: return e.rect
	return Rect2()

func _slot_at(pos: Vector2):
	for i in range(_slot_rects.size() - 1, -1, -1):
		if _slot_rects[i].rect.has_point(pos): return _slot_rects[i].key
	return null

func _draw_hud() -> void:
	var slot_texture = _texture("Content/UI/InventoryUIAtlas.png")
	var icons = _texture(SLOT_ICON_TEXTURE)
	for e in _slot_rects:
		var r: Rect2 = e.rect
		var key = e.key
		if slot_texture: _c.draw_texture_rect_region(slot_texture, r, ItemPreview.SLOT_SPRITE_RECT, Color(0.85, 0.85, 0.85) if key is Dictionary else Color.WHITE)
		else: _c.draw_rect(r, Color(0.1, 0.14, 0.12))
		if r.has_point(_mouse): _c.draw_rect(r, Color(1, 1, 1, 0.08))
		var stack: Array = _stack_at(key)
		var dragging_this = _drag != null and _drag.moved and not stack.is_empty() and stack[0] in _drag.items
		if stack.is_empty() or dragging_this:
			if key is String and key == "Hands" and slot_texture:
				_c.draw_texture_rect_region(slot_texture, r.grow(-r.size.x * 0.15), HAND_ICON, Color(1, 1, 1, 0.3))
			elif key is String and icons and SLOT_ICONS.has(key):
				var icon_rect = r.grow(-r.size.x * 0.18)
				_c.draw_texture_rect_region(icons, icon_rect, SLOT_ICONS[key], Color(1, 1, 1, 0.35))
			elif key is String:
				_text(r.position + Vector2(4, r.size.y - 6), key.left(4), Color(1, 1, 1, 0.35), 10)
			elif key is Dictionary:
				var si = _sub_slot_icon(key)
				if not si.is_empty(): _ui_sprite(si, r.get_center(), minf(r.size.x * 0.7 / maxf(si.region.size.x, si.region.size.y), 1.0), Color(1, 1, 1, 0.4))
			if key is int: _text(r.position + Vector2(4, 13), str((key + 1) % 10), Color(1, 1, 1, 0.3), 10)
			continue
		_draw_item_icon(stack[0], r, 1.0)
		if stack.size() > 1:
			var label = "x%d" % stack.size()
			var width = p._font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11)).x
			_text(r.end - Vector2(width + 4, 4), label, Color.WHITE, 11)
		if key is int: _text(r.position + Vector2(4, 13), str((key + 1) % 10), Color(1, 1, 1, 0.5), 10)
		_draw_indicator(stack[0], r)
		if key is int and key == inventory.held and slot_texture:
			var hand_size = r.size.x * 0.55
			_c.draw_texture_rect_region(slot_texture, Rect2(r.end - Vector2(hand_size * 0.8, hand_size * 0.75), Vector2(hand_size, hand_size)), HAND_ICON, Color(1, 1, 1, 0.75))
	if _drag != null and _drag.moved and not _drag.items.is_empty():
		var size = _slot_rects[0].rect.size if not _slot_rects.is_empty() else Vector2(50, 50)
		_draw_item_icon(_drag.items[0], Rect2(_mouse - size / 2.0, size), 0.85)
	var hovered = _slot_at(_mouse)
	if hovered != null and _drag == null and not _stack_at(hovered).is_empty():
		_draw_tooltip(_stack_at(hovered)[0], _rect_of(hovered))

func _sub_slot_icon(key: Dictionary) -> Dictionary:
	for sub in key.sub.comps[key.ci].subcomponents:
		if sub.component_name.to_lower() == "sloticon" and ItemPreview._attr(sub, "slotindex", "-1").to_int() == key.i: return p._sprite_info(sub, null)
	return {}

# Значок как Inventory.DrawSlot: InventoryIcon (или спрайт), вписан с отступом 10, увеличен не больше чем вдвое, с тенью
func _draw_item_icon(inst: ItemInstance, r: Rect2, alpha: float) -> void:
	var icon_comp = inst.data.get_visual_component_by_name("InventoryIcon")
	var icon = p._sprite_info(icon_comp if icon_comp else p._main_sprite(inst.data), null)
	if icon.is_empty():
		_text(r.position + Vector2(3, r.size.y / 2.0), p._display_name(inst.data).left(6), Color.WHITE, 10); return
	var k = minf(minf((r.size.x - 10.0) / icon.region.size.x, (r.size.y - 10.0) / icon.region.size.y), 2.0)
	_ui_sprite(icon, r.get_center() + Vector2(2, 2), k, Color(0, 0, 0, 0.6 * alpha))
	var tint = ItemPreview.instance_icon_tint(inst) if icon_comp else ItemPreview.instance_tint(inst)
	_ui_sprite(icon, r.get_center(), k, Color(tint, tint.a * alpha))

# Полоски, как Inventory.DrawSlot: у контейнера — сколько в нём (ContainedStateIndicator своего стиля) под слотом;
# у предмета не в полном состоянии — его condition (у контейнера — внутри слота снизу)
func _draw_indicator(inst: ItemInstance, r: Rect2) -> void:
	var ci = _indicator_container(inst)
	var height = 15.0 * (r.size.x / 60.0)
	if ci >= 0:
		var style = ItemPreview._attr(inst.comps[ci], "containedstateindicatorstyle", "default").to_lower()
		_draw_state_bar(Rect2(r.position.x + 4, r.end.y + 3, r.size.x - 8, height), contained_state(inst, ci), style)
	var hide_bar = inst._general("hideconditionbar", "false").to_lower() == "true"
	var condition_in_container = ci >= 0 and ItemPreview._attr(inst.comps[ci], "showconditionincontainedstateindicator").to_lower() == "true"
	if inst.max_condition > 0.0 and inst.condition < inst.max_condition and not hide_bar and not condition_in_container:
		var area = Rect2(r.position.x, r.end.y - 10.0 * (r.size.x / 60.0), r.size.x, 10.0 * (r.size.x / 60.0)) if ci >= 0 else Rect2(r.position.x + 4, r.end.y + 3, r.size.x - 8, height)
		_draw_state_bar(area, inst.condition_fraction(), "default")

# Какой контейнер показывает полоску (ShowContainedStateIndicator, по умолчанию — первый со слотами); -1 — никакой
func _indicator_container(inst: ItemInstance) -> int:
	for ci in inst.comps.size():
		if ItemPreview._attr(inst.comps[ci], "showcontainedstateindicator", "true").to_lower() != "false": return ci
	return -1

# Как ItemContainer.GetContainedIndicatorState: condition самого предмета (ShowConditionInContainedStateIndicator),
# иначе предмет в слоте containedstateindicatorslot — его полоска, condition или заполненность стопки; у многих слотов — доля занятых
func contained_state(inst: ItemInstance, ci: int) -> float:
	var comp = inst.comps[ci]
	if ItemPreview._attr(comp, "showconditionincontainedstateindicator").to_lower() == "true": return inst.condition_fraction()
	var slot = maxi(ItemPreview._attr(comp, "containedstateindicatorslot", "-1").to_int(), 0)
	if inst.slots[ci].size() == 1 or ItemPreview._attr(comp, "containedstateindicatorslot", "-1").to_int() > -1:
		if slot >= inst.slots[ci].size() or inst.slots[ci][slot].is_empty(): return 0.0
		var stack: Array = inst.slots[ci][slot]
		var inner: ItemInstance = stack[0]
		var inner_ci = _indicator_container(inner)
		if inner_ci >= 0: return contained_state(inner, inner_ci)
		var max_stack = inst.slot_max(ci, slot, inner)
		if max_stack <= 1: return inner.condition_fraction()
		return float(stack.size()) / float(max_stack)
	var used = inst.slots[ci].filter(func(x): return not x.is_empty()).size()
	return float(used) / float(maxi(inst.slots[ci].size(), 1))

# Полоска из спрайтов игры (Inventory.DrawItemStateIndicator): пустая — серым, заполненная — от красного через жёлтый к зелёному
func _draw_state_bar(area: Rect2, value: float, style: String) -> void:
	value = clampf(value, 0.0, 1.0)
	var tex = _texture(INDICATORS)
	var rects = INDICATOR_RECTS.get(style, INDICATOR_RECTS.default)
	var color = COLOR_EMPTY.lerp(COLOR_HALF, value * 2.0) if value < 0.5 else COLOR_HALF.lerp(COLOR_FULL, (value - 0.5) * 2.0)
	if tex == null:
		_c.draw_rect(area, COLOR_BACKGROUND); _c.draw_rect(Rect2(area.position, Vector2(area.size.x * value, area.size.y)), color * Color(1, 1, 1, 0.8)); return
	var full: Rect2 = rects[0]
	var k = minf(area.size.x / full.size.x, area.size.y / full.size.y)
	var size = full.size * k
	var at = area.get_center() - size / 2.0
	_c.draw_texture_rect_region(tex, Rect2(at, size), full, COLOR_BACKGROUND)
	if value > 0.0: _c.draw_texture_rect_region(tex, Rect2(at, Vector2(size.x * value, size.y)), Rect2(full.position, Vector2(full.size.x * value, full.size.y)), color)

# Подсказка, как Inventory.GetTooltip: название, описание, состояние, что внутри (showcontentsintooltip)
func _draw_tooltip(inst: ItemInstance, slot_rect: Rect2) -> void:
	var lines = [[p._display_name(inst.data), Color.WHITE, 13]]
	var description = ItemIcons.item_description(p.ui, inst.data)
	var font = p._font()
	var width = 280.0
	if description != "":
		for line in _wrap(description, font, 12, width): lines.append([line, UIStyle.TEXT_2, 12])
	if inst.max_condition > 0.0 and inst.condition < inst.max_condition: lines.append(["Condition: %d%%" % roundi(inst.condition_fraction() * 100.0), UIStyle.TEXT_2, 12])
	if inst._general("showcontentsintooltip", "false").to_lower() == "true" or not inst.comps.is_empty():
		var counts = {}
		for c in inst.contained(): counts[p._display_name(c.data)] = counts.get(p._display_name(c.data), 0) + 1
		for n in counts: lines.append(["    %s%s" % [n, " x%d" % counts[n] if counts[n] > 1 else ""], UIStyle.TEXT_2, 12])
	var w = 0.0
	for l in lines: w = maxf(w, font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(l[2])).x)
	var h = lines.size() * 17.0 + 10.0
	# Справа от слота, низом по слоту (как подсказка в игре), чтобы не закрывать открытые над ним слоты
	var x = slot_rect.end.x + 8.0
	if x + w + 16.0 > p.size.x - 4.0: x = slot_rect.position.x - w - 24.0
	var box = Rect2(Vector2(clampf(x, 4.0, p.size.x - w - 20.0), clampf(slot_rect.end.y - h, 4.0, p.size.y - h - 4.0)), Vector2(w + 16.0, h))
	_c.draw_rect(box, Color(0.04, 0.06, 0.06, 0.94)); _c.draw_rect(box, Color(1, 1, 1, 0.18), false, 1.0)
	for i in lines.size():
		_c.draw_string(font, box.position + Vector2(8, 18 + i * 17), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(lines[i][2]), lines[i][1])

static func _wrap(text: String, font: Font, size: int, width: float) -> Array:
	var out = []
	for paragraph in text.split("\n"):
		var line = ""
		for word in paragraph.split(" "):
			var next = word if line == "" else line + " " + word
			if font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(size)).x > width and line != "":
				out.append(line); line = word
			else: line = next
		out.append(line)
	return out.slice(0, 8)

# Вложенный инвентарь открыт, пока мышь над предметом или его слотами, и ещё полсекунды после (HideTimer)
func _update_open_inventory(dt: float) -> void:
	var hovered = _slot_at(_mouse)
	if hovered is Dictionary:
		_open_timer = 0.5; return
	if hovered != null and not _stack_at(hovered).is_empty() and _drawn_container(_stack_at(hovered)[0]) >= 0:
		_open_key = hovered; _open_timer = 0.5; return
	_open_timer -= dt
	if _open_timer <= 0.0 or hovered != null: _open_key = null

# Контейнер, чьи слоты видны (первый с drawinventory, как item.GetComponent<ItemContainer>); магазины его не показывают
func _drawn_container(inst: ItemInstance) -> int:
	for ci in inst.comps.size():
		if ItemPreview._attr(inst.comps[ci], "drawinventory", "true").to_lower() != "false": return ci
		return -1
	return -1
