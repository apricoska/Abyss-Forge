# RagdollSim.gd
# Маленький физический движок для персонажа в превью — то же, что делает Farseer в игре:
# твёрдые тела, шарниры с пределами углов (или жёсткая сварка), пол с трением и «тянущие» суставы (mouse joint),
# которыми анимация ведёт торс и голову. Единицы — метры и секунды, ось Y вверх, пол — y = 0
class_name RagdollSim
extends RefCounted

const GRAVITY = Vector2(0, -9.81)
const ITERATIONS = 8
const POSITION_ITERATIONS = 3
const FLOOR_FRICTION = 0.5
const BAUMGARTE = 0.2
const SLOP = 0.002

class Body:
	var pos := Vector2.ZERO
	var rot := 0.0
	var vel := Vector2.ZERO
	var w := 0.0
	var mass := 1.0
	var inv_mass := 1.0
	var inertia := 1.0
	var inv_inertia := 1.0
	var angular_damping := 0.0
	var friction := 0.3
	var points: Array = []      # точки касания пола: [локальная точка, радиус]
	var torque := 0.0           # момент, накопленный за шаг
	var servos: Array = []      # повороты к целевому углу за шаг: [угол, момент на радиан]

	func world_point(local: Vector2) -> Vector2:
		return pos + local.rotated(rot)

	func point_velocity(world: Vector2) -> Vector2:
		var r = world - pos
		return vel + Vector2(-w * r.y, w * r.x)

	func apply_impulse(impulse: Vector2, world: Vector2) -> void:
		vel += impulse * inv_mass
		var r = world - pos
		w += inv_inertia * (r.x * impulse.y - r.y * impulse.x)

	# Как PhysicsBody.ApplyLinearImpulse(impulse, point, maxVelocity) в игре: скорость после толчка не больше max_speed,
	# вращение — не быстрее max_spin
	func apply_impulse_capped(impulse: Vector2, world: Vector2, max_speed: float, max_spin: float) -> void:
		var new_vel = (vel + impulse * inv_mass).limit_length(max_speed)
		apply_impulse((new_vel - vel) * mass, world)
		w = clampf(w, -max_spin, max_spin)

	# Самая дальняя точка тела от центра (Body.GetMaxExtent)
	func max_extent() -> float:
		var extent = 0.0
		for p in points: extent = maxf(extent, p[0].length() + p[1])
		return extent

class Joint:
	var a: Body
	var b: Body
	var local_a := Vector2.ZERO
	var local_b := Vector2.ZERO
	var weld := false
	var limit := false
	var lower := 0.0
	var upper := 0.0
	var reference := 0.0
	var _limit_impulse := 0.0

	func angle() -> float:
		return b.rot - a.rot - reference

class Pull:   # как FixedMouseJoint: мягко тянет точку тела к цели, сила ограничена
	var body: Body
	var local := Vector2.ZERO
	var target := Vector2.ZERO
	var enabled := false
	var max_force := 0.0
	var frequency := 5.0
	var damping := 0.7
	var _impulse := Vector2.ZERO
	var _gamma := 0.0
	var _bias := Vector2.ZERO
	var _k := Transform2D.IDENTITY

var bodies: Array = []
var joints: Array = []
var pulls: Array = []

func add_body(body: Body) -> Body:
	bodies.append(body)
	return body

func add_joint(joint: Joint) -> Joint:
	joints.append(joint)
	return joint

func add_pull(pull: Pull) -> Pull:
	pulls.append(pull)
	return pull

static func _cross(w: float, r: Vector2) -> Vector2:
	return Vector2(-w * r.y, w * r.x)

# Решение 2×2: K * x = rhs, K задан столбцами x и y Transform2D
static func _solve(k: Transform2D, rhs: Vector2) -> Vector2:
	var det = k.x.x * k.y.y - k.y.x * k.x.y
	if absf(det) < 1e-12: return Vector2.ZERO
	return Vector2(k.y.y * rhs.x - k.y.x * rhs.y, -k.x.y * rhs.x + k.x.x * rhs.y) / det

static func _point_mass(a: Body, ra: Vector2, b: Body, rb: Vector2) -> Transform2D:
	var ma = a.inv_mass + (b.inv_mass if b else 0.0)
	var k = Transform2D()
	k.x = Vector2(ma + a.inv_inertia * ra.y * ra.y + (b.inv_inertia * rb.y * rb.y if b else 0.0),
		-a.inv_inertia * ra.x * ra.y - (b.inv_inertia * rb.x * rb.y if b else 0.0))
	k.y = Vector2(k.x.y, ma + a.inv_inertia * ra.x * ra.x + (b.inv_inertia * rb.x * rb.x if b else 0.0))
	k.origin = Vector2.ZERO
	return k

func step(dt: float) -> void:
	# Силы: тяжесть, накопленные моменты, затухание вращения (как AngularDamping в Farseer)
	for body in bodies:
		body.vel += GRAVITY * dt
		body.w += body.inv_inertia * body.torque * dt
		body.torque = 0.0
		# Поворот к цели (SmoothRotate в игре) — без проскока за цель: лёгкие кисти иначе дрожат от шага к шагу
		for servo in body.servos:
			var error = servo[0] - body.rot
			var dw = body.inv_inertia * servo[1] * clampf(error - body.w * dt, -PI, PI) * dt
			if dw > 0.0: body.w = minf(body.w + dw, maxf(body.w, error / dt))
			elif dw < 0.0: body.w = maxf(body.w + dw, minf(body.w, error / dt))
		body.servos.clear()
		body.w *= 1.0 / (1.0 + dt * body.angular_damping)

	# Тянущие суставы: мягкое ограничение с частотой и затуханием (формулы Box2D/Farseer mouse joint)
	for pull in pulls:
		if not pull.enabled: continue
		var body: Body = pull.body
		var omega = TAU * pull.frequency
		var d = 2.0 * body.mass * pull.damping * omega
		var k = body.mass * omega * omega
		pull._gamma = dt * (d + dt * k)
		pull._gamma = 1.0 / pull._gamma if pull._gamma != 0.0 else 0.0
		var beta = dt * k * pull._gamma
		var r = pull.local.rotated(body.rot)
		pull._k = _point_mass(body, r, null, Vector2.ZERO)
		pull._k.x.x += pull._gamma; pull._k.y.y += pull._gamma
		pull._bias = (body.pos + r - pull.target) * beta
		pull._impulse = Vector2.ZERO

	# Касания пола
	var contacts = []
	for body in bodies:
		for point in body.points:
			var center = body.world_point(point[0])
			var depth = point[1] - center.y
			if depth < -0.01: continue
			var contact_point = Vector2(center.x, center.y - point[1])
			var r = contact_point - body.pos
			contacts.append({"body": body, "point": contact_point, "r": r, "bias": maxf(depth - SLOP, 0.0) * BAUMGARTE / dt,
				"normal_mass": 1.0 / (body.inv_mass + body.inv_inertia * r.x * r.x), "tangent_mass": 1.0 / (body.inv_mass + body.inv_inertia * r.y * r.y),
				"pn": 0.0, "pt": 0.0, "friction": sqrt(body.friction * FLOOR_FRICTION)})

	for joint in joints: joint._limit_impulse = 0.0
	for _i in ITERATIONS:
		for joint in joints: _solve_joint_velocity(joint, dt)
		for pull in pulls:
			if pull.enabled: _solve_pull(pull, dt)
		for c in contacts: _solve_contact(c)

	for body in bodies:
		body.pos += body.vel * dt
		body.rot += body.w * dt

	# Поправка положений: суставы не должны расходиться
	for _i in POSITION_ITERATIONS:
		for joint in joints: _solve_joint_position(joint)

func _solve_joint_velocity(joint: Joint, dt: float) -> void:
	var a: Body = joint.a; var b: Body = joint.b
	if joint.weld or joint.limit:
		var angle = joint.angle()
		var inv_i = a.inv_inertia + b.inv_inertia
		if inv_i > 0.0:
			var cdot = b.w - a.w
			var impulse = 0.0
			if joint.weld: impulse = -(cdot + BAUMGARTE / dt * angle) / inv_i
			elif angle <= joint.lower or angle >= joint.upper:
				# Предел угла: накопленный за шаг импульс только упирает, но не тянет обратно (без «дребезга»)
				var at_lower = angle <= joint.lower
				var c = angle - (joint.lower if at_lower else joint.upper)
				var raw = -(cdot + BAUMGARTE / dt * c) / inv_i
				var old = joint._limit_impulse
				joint._limit_impulse = maxf(old + raw, 0.0) if at_lower else minf(old + raw, 0.0)
				impulse = joint._limit_impulse - old
			a.w -= a.inv_inertia * impulse
			b.w += b.inv_inertia * impulse
	var ra = joint.local_a.rotated(a.rot); var rb = joint.local_b.rotated(b.rot)
	var cdot_point = (b.vel + _cross(b.w, rb)) - (a.vel + _cross(a.w, ra))
	var impulse_point = _solve(_point_mass(a, ra, b, rb), -cdot_point)
	a.apply_impulse(-impulse_point, a.pos + ra)
	b.apply_impulse(impulse_point, b.pos + rb)

func _solve_joint_position(joint: Joint) -> void:
	var a: Body = joint.a; var b: Body = joint.b
	var ra = joint.local_a.rotated(a.rot); var rb = joint.local_b.rotated(b.rot)
	var error = (b.pos + rb) - (a.pos + ra)
	if error.length_squared() < 1e-10: return
	var correction = _solve(_point_mass(a, ra, b, rb), -error)
	a.pos -= correction * a.inv_mass
	a.rot -= a.inv_inertia * (ra.x * correction.y - ra.y * correction.x)
	b.pos += correction * b.inv_mass
	b.rot += b.inv_inertia * (rb.x * correction.y - rb.y * correction.x)

func _solve_pull(pull: Pull, dt: float) -> void:
	var body: Body = pull.body
	var r = pull.local.rotated(body.rot)
	var cdot = body.vel + _cross(body.w, r)
	var impulse = _solve(pull._k, -(cdot + pull._bias + pull._gamma * pull._impulse))
	var old = pull._impulse
	pull._impulse += impulse
	var max_impulse = pull.max_force * dt
	if pull._impulse.length_squared() > max_impulse * max_impulse:
		pull._impulse = pull._impulse.normalized() * max_impulse
	body.apply_impulse(pull._impulse - old, body.pos + r)

func _solve_contact(c: Dictionary) -> void:
	var body: Body = c.body
	var v = body.point_velocity(c.point)
	var dpn = c.normal_mass * (-v.y + c.bias)
	var pn = maxf(c.pn + dpn, 0.0)
	dpn = pn - c.pn; c.pn = pn
	body.apply_impulse(Vector2(0, dpn), c.point)
	v = body.point_velocity(c.point)
	var max_friction = c.friction * c.pn
	var pt = clampf(c.pt - c.tangent_mass * v.x, -max_friction, max_friction)
	var dpt = pt - c.pt; c.pt = pt
	body.apply_impulse(Vector2(dpt, 0), c.point)
