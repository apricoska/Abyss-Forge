# CharacterRig.gd
# Персонаж Barotrauma из файлов игры, который двигается так же, как в игре: рэгдолл из физических тел
# (RagdollSim), а анимация каждый кадр тянет торс и голову к целевым точкам, переставляет ступни
# и поворачивает части тела моментами — по правилам HumanoidAnimController и с числами из файлов анимаций игры.
# Одежда (по умолчанию — Commoner's Clothes 3 и гарнитура), голова и волосы — тоже из файлов игры.
# Физика — в метрах (ось Y вверх), наружу всё отдаётся в пикселях игры (1 м = 100 пикселей)
class_name CharacterRig
extends RefCounted

const RAGDOLL = "Content/Characters/Human/Ragdolls/HumanDefaultRagdoll.xml"
const HUMAN = "Content/Characters/Human/Human.xml"
const ANIMATION_FILES = {"walk": "HumanWalk", "run": "HumanRun", "crouch": "HumanCrouch", "swim": "HumanSwimSlow", "swim_fast": "HumanSwimFast"}
const WATER_ANIMATIONS = ["tread", "swim", "swim_fast"]
const WATER_HEIGHT = 1.5             # на какой высоте над дном плавает персонаж, м
const JOBGEAR = "Content/Items/Jobgear"
const DEFAULT_OUTFIT = ["commonerclothes3", "headset"]
const PX = 100.0                     # пикселей в метре
const STEP = 1.0 / 60.0              # шаг физики, как в игре
const ITEM_DEPTH_IN_HAND = 0.0175    # предмет в руке: перед правым плечом (0.02), за кистью (0.015)
const MAX_BODY_SPEED = 64.0          # NetConfig.MaxPhysicsBodyVelocity, м/с
const MAX_BODY_SPIN = 16.0           # NetConfig.MaxPhysicsBodyAngularVelocity, рад/с
const AIM_LIMIT = 1.45               # насколько вверх/вниз можно целиться, рад
const SKIN = Color("#f3dcc4")
const HAIR = Color("#8b7e6c")

var game_folder := ""
var limbs := {}        # тип части → {texture, region, origin, depth, scale (рисования), params_scale, joint ...}
var gait := {}         # walk/run/crouch → атрибуты файла анимации (имена в нижнем регистре)
var joint_scale := 0.5
var limb_scale := 0.5
var head_sprites := [] # волосы: [{texture, region}]
var outfit := []       # спрайты одежды в общем виде (см. parse_wearable_sprite)
var outfit_ids := []
var _textures := {}
var _catalog := []     # одежда игры: [{id, name, sprites}]

# Физика и состояние анимации
var sim: RagdollSim
var bodies := {}       # тип части → RagdollSim.Body
var pulls := {}        # тип части → RagdollSim.Pull
var joints := {}       # "родитель|часть" → RagdollSim.Joint
var _joint_px := {}    # "родитель|часть" → [точка на родителе, точка на части] в пикселях (для длин)
var collider_x := 0.0
var collider_y := 0.0                # в воде: высота «тела» персонажа (Collider в игре)
var collider_rot := 0.0              # в воде: поворот тела (плывя, персонаж ложится по направлению движения)
var collider_vel := Vector2.ZERO
var in_water := false
var swim_movement := Vector2.ZERO
var leg_cycle := 0.0
var hand_cycle := 0.0
var movement := 0.0
var walk_pos := 0.0
var item_rot := 0.0
var item := {}         # {pos, rot} предмета в руках, пиксели
var stun_time := 0.0   # оглушён (взрывом): тело обмякает, как рэгдолл в игре
var shifted := 0.0     # на сколько метров мир сдвигали назад под идущим персонажем (эффекты сдвигаются так же)
var _hands_disabled := false
var _time := 0.0
var _accumulator := 0.0
var upper_leg := 0.0; var lower_leg := 0.0; var upper_arm := 0.0; var forearm := 0.0

# null — в папке игры нет файлов персонажа
static func load_from(folder: String, gender: String = "male") -> CharacterRig:
	if folder.is_empty() or not FileAccess.file_exists(folder.path_join(RAGDOLL)): return null
	var rig = CharacterRig.new()
	rig.game_folder = folder
	if not rig._load(gender): return null
	rig.set_outfit(DEFAULT_OUTFIT)
	rig.reset()
	return rig

static func _attrs(parser: XMLParser) -> Dictionary:
	var out = {}
	for i in parser.get_attribute_count(): out[parser.get_attribute_name(i).to_lower()] = parser.get_attribute_value(i)
	return out

static func _vec(text: String, fallback := Vector2.ZERO) -> Vector2:
	var parts = text.split(",")
	return Vector2(parts[0].to_float(), parts[1].to_float()) if parts.size() >= 2 else fallback

static func _rect(text: String) -> Rect2:
	var p = text.split(",")
	return Rect2(p[0].to_float(), p[1].to_float(), p[2].to_float(), p[3].to_float()) if p.size() >= 4 else Rect2()

func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		var image = Image.load_from_file(path) if FileAccess.file_exists(path) else null
		_textures[path] = ImageTexture.create_from_image(image) if image else null
	return _textures[path]

func _load(gender: String) -> bool:
	var parser = XMLParser.new()
	if parser.open(game_folder.path_join(RAGDOLL)) != OK: return false
	var default_texture = ""; var types = {}; var current = ""
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT: continue
		var a = _attrs(parser)
		match parser.get_node_name().to_lower():
			"ragdoll":
				default_texture = a.get("texture", "").replace("[GENDER]", gender)
				limb_scale = a.get("limbscale", "0.5").to_float(); joint_scale = a.get("jointscale", "0.5").to_float()
			"limb":
				current = a.get("type", ""); types[a.get("id", "")] = current
				limbs[current] = {"params_scale": a.get("scale", "1").to_float(), "radius": a.get("radius", "0").to_float(),
					"height": a.get("height", "0").to_float(), "width": a.get("width", "0").to_float(), "density": a.get("density", "10").to_float(),
					"angular_damping": a.get("angulardamping", "5").to_float(), "friction": a.get("friction", "0.3").to_float(),
					"pull_pos": _vec(a.get("pullpos", "0,0"))}
			"sprite":
				if current == "" or limbs[current].has("texture"): continue
				var path = a.get("texture", "").replace("[GENDER]", gender)
				var limb = limbs[current]
				limb.texture = texture(game_folder.path_join(path if path != "" else default_texture))
				limb.region = _rect(a.get("sourcerect", "0,0,0,0"))
				limb.origin = _vec(a.get("origin", "0.5,0.5"), Vector2(0.5, 0.5))
				limb.depth = a.get("depth", "0.1").to_float()
				limb.scale = limb_scale * limb.params_scale
			"joint":
				var parent = types.get(a.get("limb1", ""), ""); var child = types.get(a.get("limb2", ""), "")
				_joint_px[parent + "|" + child] = [_vec(a.get("limb1anchor", "0,0")) * joint_scale, _vec(a.get("limb2anchor", "0,0")) * joint_scale,
					a.get("limitenabled", "false").to_lower() == "true", deg_to_rad(a.get("lowerlimit", "0").to_float()),
					deg_to_rad(a.get("upperlimit", "0").to_float()), a.get("weldjoint", "false").to_lower() == "true"]
	for kind in ANIMATION_FILES:
		gait[kind] = _load_attributes(game_folder.path_join("Content/Characters/Human/Animations/%s.xml" % ANIMATION_FILES[kind]))
	_load_head(gender)
	if not (limbs.has("Torso") and limbs.has("Head") and _joint_px.has("Torso|RightArm")): return false
	_measure_limbs()
	return true

func _load_attributes(path: String) -> Dictionary:
	var parser = XMLParser.new()
	if parser.open(path) != OK: return {}
	while parser.read() == OK:
		if parser.get_node_type() == XMLParser.NODE_ELEMENT: return _attrs(parser)
	return {}

# Голова: первая из листа голов; волосы: первая мужская причёска из HeadAttachments
func _load_head(gender: String) -> void:
	var head = limbs["Head"]
	var cell = head.region.size
	var parser = XMLParser.new()
	if parser.open(game_folder.path_join(HUMAN)) != OK: return
	var in_hair = false
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT: continue
		var a = _attrs(parser)
		match parser.get_node_name().to_lower():
			"wearable": in_hair = a.get("type", "").to_lower() == "hair" and gender in Array(a.get("tags", "").split(","))
			"sprite":
				if in_hair and head_sprites.is_empty():
					var index = _vec(a.get("sheetindex", "0,0"))
					head_sprites.append({"texture": texture(game_folder.path_join(a.get("texture", ""))), "region": Rect2(index * cell, cell)})

# ---------- одежда ----------

# Спрайт <Wearable> в общем виде; texture_path уже полный путь
static func parse_wearable_sprite(a: Dictionary, texture_path: String, tex: Texture2D) -> Dictionary:
	var inherit_scale = a.get("inheritscale", "")
	return {"texture": tex, "path": texture_path, "limb": a.get("limb", ""),
		"region": null if a.get("inheritsourcerect", "false") == "true" else _rect(a.get("sourcerect", "")),
		"origin": null if a.get("inheritorigin", "false") == "true" else _vec(a.get("origin", "0.5,0.5"), Vector2(0.5, 0.5)),
		"scale": a.get("scale", "1").to_float(),
		"inherit_scale": inherit_scale == "true" if inherit_scale != "" else (a.get("inheritsourcerect", "false") == "true" or a.get("inherittexturescale", "false") == "true"),
		"ignore_limb_scale": a.get("ignorelimbscale", "false") == "true", "ignore_ragdoll_scale": a.get("ignoreragdollscale", "false") == "true",
		"inherit_depth": a.get("inheritlimbdepth", "true") == "true", "depth_limb": a.get("depthlimb", ""), "depth": a.get("depth", "0.5").to_float(),
		"rotation": a.get("rotation", "0").to_float(), "hide_limb": a.get("hidelimb", "false") == "true",
		"hide_others": a.get("hideotherwearables", "false") == "true", "can_be_hidden": a.get("canbehiddenbyotherwearables", "true") != "false",
		"hide_types": Array(a.get("hidewearablesoftype", "").to_lower().split(",", false)).map(func(x): return x.strip_edges())}

# Одежда игры: предметы из Content/Items/Jobgear, у которых есть спрайты <Wearable>
func outfit_catalog() -> Array:
	if not _catalog.is_empty(): return _catalog
	var files = []
	_collect_xml(game_folder.path_join(JOBGEAR), files)
	for file in files:
		var parser = XMLParser.new()
		if parser.open(file) != OK: continue
		# Глубина вложенности: <Item> внутри предмета (например, в <Deconstruct>) — не новый предмет
		var depth = 0; var item_depth = -1; var wearable_depth = -1
		var current = {}
		while parser.read() == OK:
			var node_type = parser.get_node_type()
			if node_type == XMLParser.NODE_ELEMENT_END:
				depth -= 1
				if depth == wearable_depth: wearable_depth = -1
				if depth == item_depth:
					if current.get("sprites", []).size() > 0: _catalog.append(current)
					current = {}; item_depth = -1
				continue
			if node_type != XMLParser.NODE_ELEMENT: continue
			var a = _attrs(parser)
			var tag = parser.get_node_name().to_lower()
			if tag == "item" and item_depth == -1 and not parser.is_empty():
				current = {"id": a.get("identifier", ""), "sprites": [], "file": file}; item_depth = depth
			elif tag == "wearable" and item_depth != -1 and wearable_depth == -1 and not parser.is_empty():
				wearable_depth = depth
			elif tag == "sprite" and wearable_depth != -1 and depth == wearable_depth + 1 and a.has("limb"):
				var path = a.get("texture", "").replace("[GENDER]", "male")
				path = game_folder.path_join(path) if path.begins_with("Content/") else file.get_base_dir().path_join(path)
				current.sprites.append(parse_wearable_sprite(a, path, null))
			if not parser.is_empty(): depth += 1
	_catalog.sort_custom(func(x, y): return x.id < y.id)
	return _catalog

static func _collect_xml(dir_path: String, out: Array) -> void:
	var d = DirAccess.open(dir_path)
	if not d: return
	for f in d.get_files():
		if f.get_extension().to_lower() == "xml": out.append(dir_path.path_join(f))
	for sub in d.get_directories(): _collect_xml(dir_path.path_join(sub), out)

func set_outfit(ids: Array) -> void:
	outfit_ids = ids; outfit = []
	for entry in outfit_catalog():
		if entry.id in ids:
			for s in entry.sprites:
				var copy = s.duplicate(); copy.texture = texture(s.path)
				if copy.texture: outfit.append(copy)

# Что рисовать: части тела, одежда, волосы — {depth, texture, region, origin, pos, rot, scale, modulate}.
# extra_wearables — спрайты одежды самого предмета (в том же виде)
# Как Limb.Draw: hidelimb прячет саму часть тела (и волосы на голове), hideotherwearables — остальную одежду на этой части
# (кроме той, что canbehiddenbyotherwearables="false"), hidewearablesoftype="Hair" — волосы
func draw_entries(extra_wearables: Array = []) -> Array:
	var t = transforms()
	var hidden = {}; var entries = []
	var worn = []
	var layer = 0
	for sprites in [outfit, extra_wearables]:
		layer += 1
		for s in sprites: worn.append([s, layer])
	var only_drawable = {}
	var hidden_types = {}
	for w in worn:
		var s = w[0]
		if s.get("hide_others", false) and not only_drawable.has(s.limb): only_drawable[s.limb] = s
		for type in s.get("hide_types", []): hidden_types[type] = true
		if s.hide_limb: hidden[s.limb] = true
	for w in worn:
		var s = w[0]
		if only_drawable.has(s.limb) and only_drawable[s.limb] != s and s.get("can_be_hidden", true): continue
		var e = _wearable_entry(s, t, w[1])
		if not e.is_empty(): entries.append(e)
	for hair in (head_sprites if not hidden.has("Head") and not hidden_types.has("hair") else []):
		var head = limbs["Head"]
		entries.append({"depth": head.depth - 0.0003, "texture": hair.texture, "region": hair.region, "origin": head.origin,
			"pos": t["Head"].pos, "rot": t["Head"].rot, "scale": head.scale, "modulate": HAIR})
	for type in limbs:
		var limb = limbs[type]
		if hidden.has(type) or not t.has(type) or limb.get("texture") == null: continue
		entries.append({"depth": limb.depth, "texture": limb.texture, "region": limb.region, "origin": limb.origin,
			"pos": t[type].pos, "rot": t[type].rot, "scale": limb.scale, "modulate": SKIN})
	return entries

# Как в Limb.DrawWearable: область и центр — части тела, если наследуются; масштаб — свой × масштабы части и рэгдолла;
# глубина — у части тела (или у depthlimb) чуть ближе, иначе своя
func _wearable_entry(s: Dictionary, t: Dictionary, layer: int) -> Dictionary:
	if not limbs.has(s.limb) or not t.has(s.limb) or s.texture == null: return {}
	var limb = limbs[s.limb]
	var region = limb.region if s.region == null else s.region
	if not region.has_area(): region = Rect2(Vector2.ZERO, s.texture.get_size())
	var scale = s.scale
	if s.inherit_scale:
		if not s.ignore_limb_scale: scale *= limb.params_scale
		if not s.ignore_ragdoll_scale: scale *= limb_scale
	var depth = s.depth
	if s.inherit_depth: depth = limbs.get(s.depth_limb, limb).depth - 0.0001 * layer
	return {"depth": depth, "texture": s.texture, "region": region, "origin": limb.origin if s.origin == null else s.origin,
		"pos": t[s.limb].pos, "rot": t[s.limb].rot + deg_to_rad(s.rotation), "scale": scale, "modulate": Color.WHITE}

# ---------- рэгдолл ----------

func _measure_limbs() -> void:
	# Длины костей для IK — как CalculateLegLengths и длины рук в AnimController (между точками суставов)
	upper_leg = (_joint_px["Waist|RightThigh"][1] - _joint_px["RightThigh|RightLeg"][0]).length() / PX
	lower_leg = ((_joint_px["RightThigh|RightLeg"][1] - _joint_px["RightLeg|RightFoot"][0]).length()
		+ (_joint_px["RightLeg|RightFoot"][1] - _pull_local("RightFoot") * PX).length()) / PX
	upper_arm = (_joint_px["Torso|RightArm"][1] - _joint_px["RightArm|RightForearm"][0]).length() / PX
	forearm = ((_joint_px["RightArm|RightForearm"][1] - _joint_px["RightForearm|RightHand"][0]).length()
		+ (_joint_px["RightForearm|RightHand"][1] - _pull_local("RightHand") * PX).length()) / PX

func _pull_local(type: String) -> Vector2:
	return limbs[type].pull_pos * limbs[type].params_scale * limb_scale / PX

# Тело части: форма (радиус/высота/ширина в пикселях) задаёт массу и точки касания пола
func _make_body(type: String) -> RagdollSim.Body:
	var limb = limbs[type]
	var k = limb.params_scale * limb_scale / PX
	var r = limb.radius * k; var h = limb.height * k; var w = limb.width * k
	var body = RagdollSim.Body.new()
	var area: float; var size: Vector2
	if r > 0 and h > 0: area = PI * r * r + 2 * r * h; size = Vector2(2 * r, h + 2 * r); body.points = [[Vector2(0, h / 2), r], [Vector2(0, -h / 2), r]]
	elif r > 0 and w > 0: area = PI * r * r + 2 * r * w; size = Vector2(w + 2 * r, 2 * r); body.points = [[Vector2(w / 2, 0), r], [Vector2(-w / 2, 0), r]]
	elif r > 0: area = PI * r * r; size = Vector2(2 * r, 2 * r); body.points = [[Vector2.ZERO, r]]
	elif w > 0 and h > 0: area = w * h; size = Vector2(w, h); body.points = [[Vector2(0, maxf(h - w, 0) / 2), w / 2], [Vector2(0, -maxf(h - w, 0) / 2), w / 2]]
	else:
		var d = maxf(w, 0.05); area = PI * d * d / 4; size = Vector2(d, d); body.points = [[Vector2.ZERO, d / 2]]
	body.mass = maxf(area * limb.density, 0.05); body.inv_mass = 1.0 / body.mass
	body.inertia = body.mass * (size.x * size.x + size.y * size.y) / 12.0; body.inv_inertia = 1.0 / body.inertia
	body.angular_damping = limb.angular_damping; body.friction = limb.friction
	return body

# Новый рэгдолл в стойке: все части вертикально, торс на своей высоте; затем физика успокаивает его
func reset(water := false) -> void:
	sim = RagdollSim.new(); bodies.clear(); pulls.clear(); joints.clear(); _prev_pose.clear()
	collider_x = 0.0; movement = 0.0; walk_pos = 0.0; item_rot = 0.0; item = {}; _time = 0.0; _accumulator = 0.0; stun_time = 0.0
	in_water = water; collider_y = WATER_HEIGHT if water else 0.0; collider_rot = 0.0; collider_vel = Vector2.ZERO
	swim_movement = Vector2.ZERO; leg_cycle = 0.0; hand_cycle = 0.0
	for type in limbs:
		bodies[type] = sim.add_body(_make_body(type))
		var pull = RagdollSim.Pull.new(); pull.body = bodies[type]; pull.local = _pull_local(type)
		pull.max_force = 1000.0 * bodies[type].mass
		pulls[type] = sim.add_pull(pull)
	bodies["Torso"].pos = Vector2(0, gait.walk.get("torsoposition", "2.5").to_float() * joint_scale + (WATER_HEIGHT - 1.0 if water else 0.0))
	var placed = {"Torso": true}
	var progress = true
	while progress:
		progress = false
		for key in _joint_px:
			var parts = key.split("|")
			if placed.has(parts[0]) and not placed.has(parts[1]) and bodies.has(parts[1]):
				var a = bodies[parts[0]]; var b = bodies[parts[1]]
				var anchors = _joint_px[key]
				b.pos = a.pos + anchors[0] / PX - anchors[1] / PX
				var joint = RagdollSim.Joint.new(); joint.a = a; joint.b = b
				joint.local_a = anchors[0] / PX; joint.local_b = anchors[1] / PX
				joint.limit = anchors[2]; joint.lower = anchors[3]; joint.upper = anchors[4]; joint.weld = anchors[5]
				joints[key] = sim.add_joint(joint)
				placed[parts[1]] = true; progress = true
	for i in 90: _tick({"animation": "tread" if water else "stand"})

# ---------- анимация (по HumanoidAnimController.UpdateStanding) ----------

# Продвинуть время на dt (шагами физики по 1/60 с)
func advance(dt: float, state: Dictionary) -> void:
	# Из воды на сушу и обратно — новый рэгдолл в нужной стойке
	if (state.get("animation", "stand") in WATER_ANIMATIONS) != in_water: reset(not in_water)
	_accumulator = minf(_accumulator + dt, 0.25)
	while _accumulator >= STEP:
		_accumulator -= STEP
		_remember_pose()
		_tick(state)

func _p(params: Dictionary, key: String, fallback: float) -> float:
	return params.get(key, str(fallback)).to_float()

func _pv(params: Dictionary, key: String, fallback := Vector2.ZERO) -> Vector2:
	return _vec(params.get(key, ""), fallback)

static func _smooth(a: float, b: float, amount: float) -> float:
	var t = clampf(amount, 0.0, 1.0)
	return a + (b - a) * t * t * (3.0 - 2.0 * t)

func _joint_world(key: String) -> Vector2:
	var j: RagdollSim.Joint = joints[key]
	return j.a.world_point(j.local_a)

func _pull_world(type: String) -> Vector2:
	return bodies[type].world_point(pulls[type].local)

# PhysicsBody.SmoothRotate: момент = масса × (цель − угол на следующем шаге) × 60 × сила/100
func _smooth_rotate(type: String, target: float, force: float) -> void:
	var body: RagdollSim.Body = bodies[type]
	body.servos.append([target, body.mass * 60.0 * (force / 100.0)])

func _move_limb(type: String, target: Vector2, force: float) -> void:
	var body: RagdollSim.Body = bodies[type]
	var pull_pos = _pull_world(type)
	body.apply_impulse(((target - pull_pos) * force - body.vel * 0.5) * body.mass, pull_pos)

# Угол «той же оборотности», что и у тела (как в FootIK/HandIK)
static func _same_turn(angle: float, reference: float) -> float:
	while reference - angle > PI: angle += TAU
	while reference - angle < -PI: angle -= TAU
	return angle

static func _triangle(a: float, b: float, c: float) -> float:
	return acos(clampf((b * b + c * c - a * a) / (2.0 * b * c), -1.0, 1.0))

func _foot_ik(side: String, pos: Vector2, leg_torque: float, foot_torque: float, foot_angle: float) -> void:
	var waist_pos = _joint_world("Waist|" + side + "Thigh")
	var c = maxf(pos.distance_to(waist_pos), absf(upper_leg - lower_leg))
	var leg_angle = _same_turn((pos - waist_pos).angle() + PI / 2.0, bodies["Torso"].rot)
	var upper_angle = 0.0 if c >= upper_leg + lower_leg else _triangle(lower_leg, upper_leg, c)
	var lower_angle = 0.0 if c >= upper_leg + lower_leg else _triangle(upper_leg, lower_leg, c)
	_smooth_rotate(side + "Thigh", leg_angle + upper_angle, bodies[side + "Thigh"].mass * leg_torque)
	_smooth_rotate(side + "Leg", leg_angle - lower_angle, bodies[side + "Leg"].mass * leg_torque)
	_smooth_rotate(side + "Foot", leg_angle - (lower_angle + foot_angle), bodies[side + "Foot"].mass * foot_torque)

func _hand_ik(side: String, pos: Vector2, arm_torque: float, hand_torque: float, max_angular := INF) -> void:
	var shoulder = _joint_world("Torso|" + side + "Arm")
	var c = clampf(pos.distance_to(shoulder), absf(upper_arm - forearm), forearm + upper_arm - 0.01)
	var arm: RagdollSim.Body = bodies[side + "Arm"]
	var arm_angle = _same_turn((pos - shoulder).angle() + PI / 2.0, arm.rot)
	var upper_angle = _triangle(forearm, upper_arm, c)
	var lower_angle = _triangle(upper_arm, forearm, c)
	if absf(arm.w) < max_angular: _smooth_rotate(side + "Arm", arm_angle - upper_angle, 100.0 * arm_torque * arm.mass)
	var forearm_angle = arm_angle + lower_angle
	if absf(bodies[side + "Forearm"].w) < max_angular: _smooth_rotate(side + "Forearm", forearm_angle, 100.0 * hand_torque * bodies[side + "Forearm"].mass)
	if absf(bodies[side + "Hand"].w) < max_angular: _smooth_rotate(side + "Hand", forearm_angle, 10.0 * hand_torque * bodies[side + "Hand"].mass)

func _tick(state: Dictionary) -> void:
	_time += STEP
	var animation: String = state.get("animation", "stand")
	if stun_time > 0.0:
		stun_time = maxf(stun_time - STEP, 0.0)
		_tick_stunned(state)
		return
	if animation in WATER_ANIMATIONS:
		_tick_swim(state, animation)
		return
	# move_x — куда идти (−1…1, назад — когда персонаж целится в другую сторону); без него walk/run идут вперёд
	var move_x: float = state.get("move_x", 1.0 if animation in ["walk", "run"] else 0.0)
	var moving = animation in ["walk", "run", "crouch"] and absf(move_x) > 0.01
	var crouching = animation == "crouch"
	var params: Dictionary = gait.get(animation if animation != "stand" else "walk", gait.get("walk", {}))
	var hold: Dictionary = state.get("hold", {})
	_hands_disabled = not hold.is_empty() and _hold_cmd(state, hold).item_pos != Vector2.ZERO

	var target_movement = _p(params, "movementspeed", 1.7) * move_x * state.get("speed", 1.0) if moving else 0.0
	movement = _smooth(movement, target_movement, 0.4)
	if absf(movement) < 0.005: movement = 0.0
	collider_x += movement * STEP

	var torso: RagdollSim.Body = bodies["Torso"]; var head: RagdollSim.Body = bodies["Head"]; var waist: RagdollSim.Body = bodies["Waist"]
	var step_size = _pv(params, "stepsize", Vector2(1, 0.4)) * joint_scale
	var walk_x = cos(walk_pos); var walk_y = sin(walk_pos)
	step_size = Vector2(step_size.x * walk_x, step_size.y * walk_y)
	var foot_mid = collider_x
	var get_up = _p(params, "getupforce", 1.0) / joint_scale * maxf(head.pos.y, 0.5)

	for type in ["Torso", "Head", "Waist"]: pulls[type].enabled = true
	var step_lift = 0.0
	if moving:
		step_lift = sin(walk_pos * _p(params, "stepliftfrequency", 2.0) + PI * _p(params, "stepliftoffset", 0.0)) * _p(params, "stepliftamount", 3.0) / 100.0
	var crouch_params = gait.get("crouch", {})
	var down = _p(crouch_params, "movedownamountwhenstationary", 0.25) if crouching else 0.0
	var torso_target = Vector2(foot_mid + movement * _p(params, "torsoleanamount", 0.05), step_lift + _p(params, "torsoposition", 2.5) * joint_scale - down)
	pulls["Torso"].target = Vector2(_smooth(torso.pos.x, torso_target.x, get_up), _smooth(torso.pos.y, torso_target.y, get_up))
	var head_target = Vector2(foot_mid + movement * _p(params, "headleanamount", 0.05), step_lift * _p(params, "stepliftheadmultiplier", 1.0) + _p(params, "headposition", 3.2) * joint_scale - down)
	pulls["Head"].target = Vector2(_smooth(head.pos.x, head_target.x, get_up * 1.2), _smooth(head.pos.y, head_target.y, get_up * 1.2))
	pulls["Waist"].target = waist.pos + Vector2(movement * 0.06, 0)

	var torso_angle = deg_to_rad(_p(params, "torsoangle", 0.0))
	if crouching: torso_angle -= _p(crouch_params, "extratorsoanglewhenstationary", 0.4)
	_smooth_rotate("Torso", torso_angle, _p(params, "torsotorque", 100.0))
	var head_angle = deg_to_rad(_p(params, "headangle", 0.0))
	if crouching: head_angle -= _p(crouch_params, "extraheadanglewhenstationary", 0.2)
	_smooth_rotate("Head", head_angle, _p(params, "headtorque", 60.0))

	var foot_angle = deg_to_rad(_p(params, "footangle", 5.0))
	if moving:
		walk_pos -= deg_to_rad(_p(params, "cyclespeed", 3.0)) * movement
		var foot_offset = _pv(params, "footmoveoffset") * joint_scale
		var lift_factor = _p(params, "footlifthorizontalfactor", 0.0)
		for i in [-1, 1]:
			var side = "Left" if i == -1 else "Right"
			var foot_pos = step_size * -i + Vector2(signf(movement) * foot_offset.x, foot_offset.y)
			if foot_pos.y < 0.0: foot_pos.y = -0.15
			if lift_factor > 0:
				var x_diff = bodies[side + "Foot"].pos.x - waist.pos.x + foot_offset.x
				var lo = inverse_lerp(1, 0, lift_factor); var hi = 1 + inverse_lerp(0, 1, lift_factor)
				foot_pos.y *= lerpf(lo, hi, clampf(inverse_lerp(joint_scale, -joint_scale, x_diff), 0.0, 1.0))
			foot_pos.y = minf(waist.pos.y - 0.4, foot_pos.y)
			var target = Vector2(collider_x, 0) + foot_pos
			_move_limb(side + "Foot", target, _p(params, "footmovestrength", 6.0))
			_foot_ik(side, target, _p(params, "legbendtorque", 15.0), _p(params, "foottorque", 70.0), foot_angle)
		var hand_move = _pv(params, "handmoveamount", Vector2(0.4, 0.08))
		var lower_y = _p(params, "handclampy", -1.0)
		var hand = Vector2(-walk_x * hand_move.x, lower_y + absf(sin(walk_pos - PI * 1.5) * hand_move.y))
		var addition = _pv(params, "handmoveoffset") * joint_scale
		addition.x *= signf(movement)
		if not _hands_disabled:
			_hand_ik("Right", torso.pos + addition + Vector2(-hand.x, hand.y if signf(walk_x) == 1.0 else lower_y), _p(params, "armmovestrength", 1.0), _p(params, "handmovestrength", 1.0))
		if not (_hands_disabled and hold.two_handed):
			_hand_ik("Left", torso.pos + addition + Vector2(hand.x, hand.y if signf(walk_x) == -1.0 else lower_y), _p(params, "armmovestrength", 1.0), _p(params, "handmovestrength", 1.0))
	else:
		var standing = _pv(params, "stepsizewhenstanding")
		for i in [-1, 1]:
			var foot_pos: Vector2
			if crouching:
				foot_pos = Vector2(signf(step_size.x * i if step_size.x != 0 else float(i)) * 0.35, 0.0)
				if foot_pos.x < 0: foot_pos.y += 0.15
				foot_pos.x += collider_x
			else:
				var foot_x = step_size.x * i * 0.2
				if standing != Vector2.ZERO: foot_x = (signf(step_size.x) if step_size.x != 0 else 1.0) * standing.x * i
				foot_pos = Vector2(collider_x + foot_x, -0.1)
			foot_pos.y = maxf(minf(0.0, foot_pos.y + 0.5), foot_pos.y)
			var side = "Right" if i == -1 else "Left"
			var force = _p(params, "footmovestrength", 6.0) * (2.0 if crouching else 1.0)
			var bend = 100.0 if crouching else _p(params, "legbendtorque", 15.0)
			_move_limb(side + "Foot", foot_pos, force)
			_foot_ik(side, foot_pos, bend, _p(params, "foottorque", 70.0), foot_angle)
		for side in ["Right", "Left"]:
			if _hands_disabled and (side == "Right" or hold.two_handed): continue
			var arm: RagdollSim.Body = bodies[side + "Arm"]
			if absf(arm.w) < 10.0: _smooth_rotate(side + "Arm", clampf(-arm.w, -0.5, 0.5), arm.mass * 50.0 * _p(params, "armmovestrength", 1.0))
			var elbow: RagdollSim.Joint = joints[side + "Arm|" + side + "Forearm"]
			var fore: RagdollSim.Body = bodies[side + "Forearm"]
			# Локоть к естественному сгибу (нижний предел), запястье прямо — как в игре, но поворотом к цели без проскока
			if absf(bodies[side + "Hand"].w) < 10.0:
				fore.servos.append([arm.rot + elbow.reference + elbow.lower, fore.mass * 100.0 * _p(params, "armmovestrength", 1.0)])
			var hand_body: RagdollSim.Body = bodies[side + "Hand"]
			hand_body.servos.append([fore.rot, hand_body.mass * 100.0 * _p(params, "handmovestrength", 1.0)])

	if hold.is_empty(): item = {}
	else: _hold_item(state, hold, params)

	sim.step(STEP)
	_recentre()

# Персонаж уходит далеко при ходьбе — сдвигаем всё обратно, чтобы числа оставались маленькими
func _recentre() -> void:
	if absf(collider_x) <= 50.0: return
	var dx = 50.0 * signf(collider_x)
	for body in sim.bodies: body.pos.x -= dx
	collider_x -= dx; shifted += dx

# Оглушённый персонаж — просто рэгдолл: анимация не держит тело, «тело» персонажа следует за торсом.
# Предмет остаётся в руке
func _tick_stunned(state: Dictionary) -> void:
	for type in pulls: pulls[type].enabled = false
	var hold: Dictionary = state.get("hold", {})
	if hold.is_empty(): item = {}
	else: _hold_item({"cmd": {"item_pos": Vector2.ZERO, "aim": false, "hold_angle": deg_to_rad(hold.hold_angle)}}, hold, {})
	if in_water: _apply_water_forces()
	sim.step(STEP)
	collider_x = bodies["Torso"].pos.x
	_recentre()

# Повернуться в воде (Ragdoll.Flip в игре): поза отражается вокруг тела, скорости и наклон — тоже.
# Вызывается, когда тело при развороте проходит вертикаль, поэтому на глаз поворот плавный
func mirror_pose() -> void:
	for type in bodies:
		var b: RagdollSim.Body = bodies[type]
		b.pos.x = 2.0 * collider_x - b.pos.x; b.rot = -b.rot; b.vel.x = -b.vel.x; b.w = -b.w
	collider_rot = -collider_rot; collider_vel.x = -collider_vel.x; swim_movement.x = -swim_movement.x
	hand_cycle = -hand_cycle
	_prev_pose.clear()

# ---------- плавание (по HumanoidAnimController.UpdateSwimming) ----------

func _tick_swim(state: Dictionary, animation: String) -> void:
	var params: Dictionary = gait.get("swim_fast" if animation == "swim_fast" else "swim", {})
	var hold: Dictionary = state.get("hold", {})
	_hands_disabled = not hold.is_empty() and _hold_cmd(state, hold).item_pos != Vector2.ZERO
	var torso: RagdollSim.Body = bodies["Torso"]; var head: RagdollSim.Body = bodies["Head"]; var waist: RagdollSim.Body = bodies["Waist"]
	# swim — куда плыть (вектор до 1, ось Y вверх); без него swim плывёт вперёд
	var target = Vector2(_p(params, "movementspeed", 1.5), 0.0) if animation != "tread" else Vector2.ZERO
	if state.has("swim"): target = (state.swim as Vector2).limit_length(1.0) * _p(params, "movementspeed", 1.5)
	target *= state.get("swim_speed", 1.0)
	# Скутер тянет туда, куда целятся (Propulsion в игре задаёт TargetMovement и толкает тело)
	var propel: Vector2 = state.get("propel", Vector2.ZERO)
	if propel != Vector2.ZERO: target = propel
	var target_speed = target.length()
	# Целясь в воде (и со скутером), тело поворачивается грудью к курсору, как HumanoidAnimController игры;
	# цель — вправо (вперёд) ровно, вверх — откинувшись назад
	if state.get("aim_swim", false) and state.has("aim_target"):
		var to_aim: Vector2 = (state.aim_target as Vector2) / PX + Vector2(collider_x, 0) - torso.pos
		if to_aim.length() > 0.05:
			collider_rot = lerp_angle(collider_rot, clampf(to_aim.angle(), -PI / 2.0, PI / 2.0), clampf(5.0 * STEP, 0.0, 1.0))
	elif target_speed > 0.1:
		collider_rot = lerp_angle(collider_rot, target.angle() - PI / 2.0, clampf(_p(params, "steertorque", 2.0) * STEP * 1.5, 0.0, 1.0))
	else:
		# В игре без управления тело остаётся как было; в превью «на месте» — выпрямляемся, чтобы было видно
		collider_rot = lerp_angle(collider_rot, 0.0, clampf(STEP * 1.5, 0.0, 1.0))
	var up = Vector2(sin(-collider_rot), cos(-collider_rot))
	for type in pulls: pulls[type].enabled = false
	_move_limb_center("Torso", Vector2(collider_x, collider_y) + up * 0.4, 5.0)
	swim_movement = Vector2(_smooth(swim_movement.x, target.x, 0.3), _smooth(swim_movement.y, target.y, 0.3))
	_smooth_rotate("Torso", collider_rot + deg_to_rad(_p(params, "torsoangle", 0.0)), _p(params, "torsotorque", 20.0))
	_smooth_rotate("Head", collider_rot + deg_to_rad(_p(params, "headangle", 20.0)), _p(params, "headtorque", 10.0))
	collider_vel = collider_vel.lerp(swim_movement, 0.4)
	collider_x += collider_vel.x * STEP
	collider_y = clampf(collider_y + collider_vel.y * STEP, 0.6, state.get("ceiling", 4.0) - 0.6) if state.has("swim") else WATER_HEIGHT

	walk_pos += swim_movement.length()
	leg_cycle += minf(swim_movement.length_squared(), 1.0)
	hand_cycle += deg_to_rad(_p(params, "handcyclespeed", 2.1)) * signf(swim_movement.x)
	var leg_multiplier = 1.0
	if swim_movement.length_squared() < 0.001:
		leg_multiplier = 0.3; leg_cycle += 0.4; hand_cycle += 0.1
	var foot_pos = waist.pos - up * (upper_leg + lower_leg)
	var kick = Vector2(sin(leg_cycle / _p(params, "legcyclelength", 8.0)) * _p(params, "legmoveamount", 0.4) * leg_multiplier, 0.0).rotated(collider_rot)
	var leg_torque = _p(params, "legtorque", 12.0) * 1.2
	var foot_angle = deg_to_rad(_p(params, "footangle", 65.0))
	_foot_ik("Right", foot_pos - kick, leg_torque, _p(params, "foottorque", 1.0), foot_angle)
	_foot_ik("Left", foot_pos + kick, leg_torque, _p(params, "foottorque", 1.0), foot_angle)

	var hand_pos = (torso.pos + head.pos) / 2.0
	var arm_strength = _p(params, "armmovestrength", 2.0); var hand_strength = _p(params, "handmovestrength", 0.5)
	if target_speed < 0.001:
		# На месте руки просто плавают вокруг
		hand_pos += Vector2(0.2, 0).rotated(torso.rot)
		if not _hands_disabled: _move_limb("RightHand", hand_pos + Vector2(sin(hand_cycle / 1.5) * 0.1, sin(hand_cycle / 3.5) * 0.1 - 0.25), arm_strength)
		if not (_hands_disabled and hold.two_handed): _move_limb("LeftHand", hand_pos + Vector2(sin(hand_cycle / 2.0) * 0.1, sin(hand_cycle / 3.0) * 0.1 - 0.25), arm_strength)
	else:
		hand_pos += head.vel.limit_length(1.0) * 0.1
		var amount = _pv(params, "handmoveamount", Vector2(0.53, 0.06)); amount = Vector2(amount.y, amount.x)
		var offset = _pv(params, "handmoveoffset"); offset = Vector2(offset.y, offset.x)
		var cycle_speed = _p(params, "cyclespeed", 3.6)
		var hx = cos(hand_cycle) * amount.x * cycle_speed; var hy = sin(hand_cycle) * amount.y * cycle_speed
		if not _hands_disabled:
			var right = Vector2(-hx, -hy) + offset; right.x = maxf(0.3, right.x)
			_hand_ik("Right", hand_pos + right.rotated(torso.rot), arm_strength, hand_strength)
		if not (_hands_disabled and hold.two_handed):
			var left = Vector2(hx, hy) + offset; left.x = maxf(0.3, left.x)
			_hand_ik("Left", hand_pos + left.rotated(torso.rot), arm_strength, hand_strength)
	for side in ["Right", "Left"]:
		var hand_body: RagdollSim.Body = bodies[side + "Hand"]
		hand_body.servos.append([bodies[side + "Forearm"].rot, hand_body.mass * 100.0 * hand_strength])

	if hold.is_empty(): item = {}
	else: _hold_item(state, hold, params)
	_apply_water_forces()
	sim.step(STEP)
	_recentre()

# Как PhysicsBody.ApplyWaterForces: выталкивающая сила почти равна весу, сопротивление растёт с квадратом скорости
func _apply_water_forces() -> void:
	for type in bodies:
		var body: RagdollSim.Body = bodies[type]
		var limb = limbs[type]
		var k = limb.params_scale * limb_scale / PX
		var force = Vector2(0, body.mass * 9.6)
		var speed = body.vel.length()
		if speed > 0.003:
			var drag = pow(speed * 2.0, 2) * maxf(limb.height * k + limb.radius * k * 2.0, limb.height * k)
			force += minf(drag, body.mass * 500.0) * -body.vel / speed
		body.vel += force * body.inv_mass * STEP
		body.torque += body.w * body.mass * -0.08

func _move_limb_center(type: String, target: Vector2, force: float) -> void:
	var body: RagdollSim.Body = bodies[type]
	body.apply_impulse(((target - body.pos) * force - body.vel * 0.5) * body.mass, body.pos)

# Взрыв рядом — как Explosion.DamageCharacters: каждую часть тела толкает от центра с силой force × (1 − расстояние/range)
# (расстояние — от края части), в точку на её краю, скорость не больше 64 × 0.2 м/с. pos — пиксели мира.
# Возвращает наибольшую долю силы, дошедшую до тела (0 — взрыв не достал): на неё умножается оглушение
func apply_explosion(pos_px: Vector2, range_px: float, force: float, falloff := true) -> float:
	var center = pos_px / PX; var reach = range_px / PX
	var strongest = 0.0
	for type in bodies:
		var body: RagdollSim.Body = bodies[type]
		var extent = body.max_extent()
		var distance = maxf(body.pos.distance_to(center) - extent, 0.0)
		if distance > reach or reach <= 0.0: continue
		var factor = 1.0 - distance / reach if falloff else 1.0
		strongest = maxf(strongest, factor)
		if force == 0.0 or body.pos == center: continue
		var direction = (body.pos - center).normalized()
		body.apply_impulse_capped(direction * factor * force, body.pos - direction * extent, MAX_BODY_SPEED * 0.2, MAX_BODY_SPIN)
	return strongest

# Оглушение (Affliction "stun"): на столько секунд персонаж обмякает
func stun(seconds: float) -> void:
	stun_time = maxf(stun_time, seconds)

# Толчок части тела (бросок толкает голову и торс вперёд), импульс в кг·м/с
func push(type: String, impulse: Vector2) -> void:
	if bodies.has(type): bodies[type].apply_impulse_capped(impulse, bodies[type].pos, MAX_BODY_SPEED, MAX_BODY_SPIN)

# Рывок при ударе (MeleeWeapon swingforce): все части, кроме ног, получают скорость force, торс — вдвое больше
func lunge(force: Vector2) -> void:
	if in_water: return
	for type in bodies:
		if "Thigh" in type or "Leg" in type or "Foot" in type: continue
		var body: RagdollSim.Body = bodies[type]
		body.apply_impulse(force * body.mass * (2.0 if type == "Torso" else 1.0), body.pos)

# Поза предмета на этот шаг (как аргументы AnimController.HoldItem): item_pos — от плеча, м (0 — просто в кисти);
# aim — направлять на курсор (aimable = false — прямо вперёд); hold_angle и relative — углы, рад
func _hold_cmd(state: Dictionary, hold: Dictionary) -> Dictionary:
	var cmd: Dictionary = state.get("cmd", {})
	if not cmd.is_empty(): return cmd
	return {"item_pos": hold.hold_pos / PX, "aim": false, "hold_angle": deg_to_rad(hold.hold_angle)}

# Как AnimController.HoldItem: предмет — от плеча на item_pos (повёрнутый на угол предмета), руки тянутся
# к его рукояткам, а сам предмет стоит так, чтобы handle1 был в правой руке
func _hold_item(state: Dictionary, hold: Dictionary, params: Dictionary) -> void:
	var cmd = _hold_cmd(state, hold)
	var torso_rot = bodies["Torso"].rot
	var shoulder = _joint_world("Torso|RightArm")
	var item_pos: Vector2 = cmd.item_pos
	var hold_angle: float = cmd.hold_angle
	if cmd.get("aim", false) and item_pos != Vector2.ZERO and stun_time <= 0.0:
		var target = state.get("aim_target")
		var toward_cursor = target != null and cmd.get("aimable", true)
		var diff = (target / PX + Vector2(collider_x, 0) - shoulder) if toward_cursor else Vector2.from_angle(torso_rot)
		# Персонаж в превью всегда смотрит вправо — целиться можно только в правую половину
		hold_angle = clampf(diff.angle(), -AIM_LIMIT, AIM_LIMIT) - torso_rot
	var item_angle = torso_rot + hold_angle
	var handles = [hold.handle1 * hold.scale / PX, hold.handle2 * hold.scale / PX]
	var transformed = [handles[0].rotated(item_rot), handles[1].rotated(item_rot)]
	var hold_pos: Vector2
	var right_hand = _pull_world("RightHand")
	if item_pos == Vector2.ZERO:
		hold_pos = right_hand - transformed[0]
		item_angle = bodies["RightHand"].rot + hold_angle - PI / 2.0
	else:
		hold_pos = shoulder + item_pos.rotated(item_angle)
	var current = right_hand - transformed[0]
	# Поворот предмета к цели плавно (MathHelper.SmoothStep за dt × 25), при большом развороте — сразу
	var diff_angle = wrapf(item_angle + cmd.get("relative", 0.0) - item_rot, -PI, PI)
	var t = clampf(STEP * 25.0, 0.0, 1.0)
	item_rot = item_rot + diff_angle if absf(diff_angle) > PI * 0.9 else item_rot + diff_angle * t * t * (3.0 - 2.0 * t)
	item = {"pos": current * PX - Vector2(collider_x * PX, 0), "rot": item_rot}
	if item_pos != Vector2.ZERO and stun_time <= 0.0:
		_hand_ik("Right", hold_pos + transformed[0], _p(params, "armikstrength", 3.0), _p(params, "handikstrength", 10.0), 15.0)
		if hold.two_handed: _hand_ik("Left", hold_pos + transformed[1], _p(params, "armikstrength", 3.0), _p(params, "handikstrength", 10.0), 15.0)

# Положения частей в пикселях (ось Y вверх) относительно персонажа: камера следует за ним при ходьбе
# Поза для рисования — среднее двух последних шагов физики: моторы суставов на каждом шаге чуть перелетают цель
# и возвращаются, и стоящий персонаж дрожал; среднее гасит это полностью (запаздывание — полшага, ~8 мс)
var _prev_pose := {}

func _remember_pose() -> void:
	for type in bodies: _prev_pose[type] = [bodies[type].pos - Vector2(collider_x, 0), bodies[type].rot]

func transforms() -> Dictionary:
	var out = {}
	for type in bodies:
		var pos = bodies[type].pos - Vector2(collider_x, 0)
		var rot = bodies[type].rot
		if _prev_pose.has(type):
			pos = (pos + _prev_pose[type][0]) * 0.5
			rot = lerp_angle(_prev_pose[type][1], rot, 0.5)
		out[type] = {"pos": pos * PX, "rot": rot}
	return out

# Где мир под ногами относительно персонажа (для бегущей сетки пола), пиксели
func ground_offset() -> float:
	return collider_x * PX

func shoulder_px() -> Vector2:
	return (_joint_world("Torso|RightArm") - Vector2(collider_x, 0)) * PX

func hand_px(side: String) -> Vector2:
	return (_pull_world(side + "Hand") - Vector2(collider_x, 0)) * PX
