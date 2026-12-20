extends Node
# Activador de física de logística (lo crea solo Fisica.asegurar_activador,
# colgado de la raíz del árbol, así sirve en el juego y en la escena de prueba).
#
# 1) Rendimiento: cada 0,4 s revisa los objetos del grupo "fisica_logistica".
#    Los que están lejos de la cámara y quietos se congelan (estáticos, costo
#    casi cero). Cuando te acercás se descongelan dormidos: no gastan nada hasta
#    que algo los toca, pero responden enseguida. Tope de cuerpos despiertos:
#    si hay demasiados, los que ya casi no se mueven se duermen a la fuerza.
# 2) Empujes: el jugador, el retráctil y el montacargas son CharacterBody3D y
#    Godot no los deja empujar cuerpos rígidos. Acá leemos sus choques del
#    cuadro y le damos al objeto un empujón SUAVE y según su masa, en el punto
#    de contacto (si le das de costado, gira un poco):
#      - props quietos (StaticBody3D con meta "prop": sillas, conos, tachos,
#        cajas sueltas...) se despiertan (Fisica.despertar_prop) y se empujan;
#      - palets de Ampliacion (meta "fisica") se pasan a física (Destruccion);
#      - palets de la nave / del canal (estáticos) con un golpe fuerte de un
#        equipo se prueban con física temporal (fisica/PaletTemporal.gd).
#    El montacargas ya empuja los props y palets de Ampliacion por
#    Destruccion.gd; acá solo empuja los palets de la nave / del canal.
# 3) Empleados (NPC): cada 0,1 s miramos qué tocan al caminar y lo empujamos
#    igual que al jugador (más suave).

const GRUPO := "fisica_logistica"
const RADIO_ACTIVO := 18.0       # m: más cerca que esto, todo descongelado
const RADIO_CONGELAR := 26.0     # m: más lejos y quieto, se congela
const CADA := 0.4                # s entre revisiones

## Empujadores conocidos: nombre del nodo -> [masa kg, fuerza máx N]
const EMPUJADORES := {
	"jugador": [80.0, 380.0],
	"Retractil": [1800.0, 6000.0],
	"Montacargas": [2500.0, 9000.0],     # solo palets de la nave / del canal
}
## Empujón de una persona: fracción de su velocidad que le pasa a un objeto
## de masa ~0 (después baja con la masa: K_PERSONA * M_REF / (M_REF + masa)).
const K_PERSONA := 0.75
const M_REF := 20.0
## El empujón de una persona no va más arriba que esto (m desde la base del
## objeto, y nunca más del 60 % de su alto): las cosas altas giran y se corren,
## no se vuelcan por un roce.
const ALTURA_EMPUJE := 0.55
## Golpe de un equipo a un palet de la nave / canal: velocidad mínima (m/s) y
## fracción de la velocidad que le pasa (con la masa del equipo).
const V_GOLPE_PALET := 0.45
const K_GOLPE_PALET := 0.55
## Tope de cuerpos de logística despiertos a la vez (web)
const MAX_DESPIERTOS := 40
const T_MAX_DESPIERTO := 20.0        # s: más que esto despierto y lento → a dormir
const CADA_NPC := 0.1
const FUERZA_NPC := 260.0

var t := 0.0
var empujadores: Array = []      # [[CharacterBody3D, masa, fuerza]]
var t_buscar := 0.0
var pendientes: Array = []       # [[CharacterBody3D, cuerpo]] excepciones de choque a quitar al separarse
var activos := 0                 # cuerpos despiertos (para medir)
var congelados := 0
var despierto_desde := {}        # RigidBody3D -> segundos despierto
var t_npc := 0.0
var npcs: Array = []             # [[nodo, última posición]]
var destruccion: Node = null


func _process(delta: float) -> void:
	t += delta
	if t < CADA:
		return
	t = 0.0
	_revisar_pendientes()
	var foco := _foco()
	activos = 0
	congelados = 0
	for n in get_tree().get_nodes_in_group(GRUPO):
		var rb := n as RigidBody3D
		if rb == null or rb.has_meta("agarrado") or not rb.is_inside_tree():
			continue
		var d := rb.global_position.distance_to(foco)
		if rb.freeze:
			if rb.has_meta("congelado") and d < RADIO_ACTIVO:
				rb.remove_meta("congelado")
				rb.freeze = false
				rb.sleeping = true          # dormido: no cuesta hasta que lo toquen
			else:
				congelados += 1
			continue
		if not rb.sleeping:
			activos += 1
			despierto_desde[rb] = float(despierto_desde.get(rb, 0.0)) + CADA
		else:
			despierto_desde.erase(rb)
		if d > RADIO_CONGELAR and rb.get("congelar_lejos") != false \
				and (rb.sleeping or rb.linear_velocity.length() < 0.05):
			rb.set_meta("congelado", true)
			rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			rb.freeze = true
	_tope_despiertos()


# Demasiados despiertos (o alguno que no se duerme nunca): los lentos a dormir.
func _tope_despiertos() -> void:
	var exceso := activos - MAX_DESPIERTOS
	for rb in despierto_desde.keys():
		if not is_instance_valid(rb):
			despierto_desde.erase(rb)
			continue
		var r := rb as RigidBody3D
		var lento := r.linear_velocity.length() < 0.25 and r.angular_velocity.length() < 0.5
		if lento and (exceso > 0 or float(despierto_desde[rb]) > T_MAX_DESPIERTO):
			r.sleeping = true
			despierto_desde.erase(rb)
			exceso -= 1


func _foco() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam:
		return cam.global_position
	return Vector3.ZERO


func _physics_process(delta: float) -> void:
	t_buscar -= delta
	if t_buscar <= 0.0:
		t_buscar = 2.0
		_buscar_empujadores()
	for e in empujadores:
		if not is_instance_valid(e[0]):
			continue                     # cambio de escena: se borró
		var cb := e[0] as CharacterBody3D
		if not cb.is_inside_tree() or cb.collision_mask == 0 or not cb.can_process():
			continue
		var persona: bool = e[1] < 200.0
		var montacargas: bool = cb.name == "Montacargas"
		for i in cb.get_slide_collision_count():
			var c := cb.get_slide_collision(i)
			var obj := c.get_collider() as Node
			if obj == null:
				continue
			if obj is StaticBody3D:
				_tocar_estatico(cb, obj as StaticBody3D, c, e, persona, montacargas, delta)
				continue
			var rb := obj as RigidBody3D
			if rb == null or rb.has_meta("agarrado"):
				continue
			if rb.has_meta("doble_de"):
				if not persona:
					_golpe_palet(cb, rb, c, float(e[1]))
				continue
			if montacargas or not rb.is_in_group(GRUPO):
				continue                 # al montacargas lo maneja Destruccion
			_empujar(rb, c, cb, float(e[2]), delta, persona)
	t_npc -= delta
	if t_npc <= 0.0:
		t_npc = CADA_NPC
		_empujes_npc()


# El personaje chocó algo estático: ¿es algo que se puede despertar?
func _tocar_estatico(cb: CharacterBody3D, obj: StaticBody3D, c: KinematicCollision3D, e: Array,
		persona: bool, montacargas: bool, delta: float) -> void:
	if obj.has_meta("prop"):
		if montacargas:
			return                       # lo empuja Destruccion
		var rb := Fisica.despertar_prop(obj)
		if rb:
			_empujar(rb, c, cb, float(e[2]), delta, persona)
	elif obj.has_meta("fisica") and not montacargas:
		# Palet de Ampliacion: con un empujón de verdad pasa a tener física
		if _vel_contra(cb, c) > 0.3 and _destruccion(cb):
			destruccion._a_dinamico(obj)
	elif obj.is_in_group("palets") and not persona:
		_golpe_palet(cb, obj, c, float(e[1]))


# Velocidad con la que el personaje va contra lo que tocó (m/s, horizontal)
func _vel_contra(cb: CharacterBody3D, c: KinematicCollision3D) -> float:
	var n := -c.get_normal()
	n.y = 0.0
	if n.length() < 0.3:
		return 0.0
	n = n.normalized()
	var v := maxf(cb.velocity.dot(n), cb.get_real_velocity().dot(n))
	# El jugador guarda a dónde quería ir (move_and_slide le borra lo que chocó)
	var quiere = cb.get("vel_deseada")
	if quiere is Vector3:
		v = maxf(v, (quiere as Vector3).dot(n))
	var delta := get_physics_process_delta_time()
	return maxf(v, c.get_remainder().dot(n) / maxf(delta, 0.001))


# Equipo contra un palet de la nave / del canal: si va rápido, física temporal
func _golpe_palet(cb: CharacterBody3D, p: Node3D, c: KinematicCollision3D, masa_eq: float) -> void:
	var v := _vel_contra(cb, c)
	if p is StaticBody3D and v < V_GOLPE_PALET:
		return
	if p is RigidBody3D and v < 0.1:
		return
	var tp := Fisica.palet_temporal(cb)
	if tp == null:
		return
	var est: Node3D = p.get_meta("doble_de") if p.has_meta("doble_de") else p
	if not is_instance_valid(est):
		return
	if cb.get("dentro") == est or cb.get("palet") == est or cb.get("carga") == est:
		return
	var n := -c.get_normal()
	n.y = 0.0
	n = n.normalized()
	var m := 300.0
	if p is RigidBody3D:
		m = (p as RigidBody3D).mass
	else:
		m = 25.0 + float(p.get_meta("alto", 1.0)) * 250.0
	var objetivo := v * K_GOLPE_PALET * masa_eq / (masa_eq + m)
	var actual := 0.0
	if p is RigidBody3D:
		actual = (p as RigidBody3D).linear_velocity.dot(n)
	var falta := objetivo - actual
	if falta <= 0.0:
		return
	var punto := c.get_position()
	var ab := Fisica.aabb_mundo(p)
	punto.y = clampf(punto.y, ab.position.y + 0.05, minf(ab.end.y - 0.02, ab.position.y + 0.6))
	tp.golpear(est, n * falta * m, punto)


# Empujón suave en el punto de contacto (si le das en la punta, gira).
# persona: el objetivo es una fracción de tu velocidad que baja con la masa,
# y la fuerza tiene tope (380 N): lo liviano se corre y gira, lo pesado no.
func _empujar(rb: RigidBody3D, c: KinematicCollision3D, cb: CharacterBody3D, fuerza: float, delta: float, persona := true) -> void:
	var n := -c.get_normal()
	n.y = 0.0
	if n.length() < 0.3:
		return                       # lo pisás, no lo empujás
	n = n.normalized()
	var v := _vel_contra(cb, c)
	if v < 0.05:
		v = 0.6                      # pegado al objeto y caminando contra él
	var objetivo := minf(v, 4.0)
	if persona:
		objetivo *= K_PERSONA * M_REF / (M_REF + rb.mass)
	var falta := objetivo - rb.linear_velocity.dot(n)
	if falta <= 0.0:
		return
	Fisica.despertar_columna(rb)
	var j := minf(falta * rb.mass, fuerza * delta)
	var punto := c.get_position()
	# El empujón no puede ir más arriba que el objeto ni más abajo que su base
	var ab := Fisica.aabb_mundo(rb)
	var tope := ab.end.y - 0.02
	if persona:
		tope = minf(tope, ab.position.y + minf(ALTURA_EMPUJE, ab.size.y * 0.6))
	punto.y = clampf(punto.y, ab.position.y + 0.05, maxf(tope, ab.position.y + 0.05))
	rb.apply_impulse(n * j, punto - rb.global_position)
	rb.sleeping = false


# ---------- Empleados (NPC) ----------

func _empujes_npc() -> void:
	var lista := get_tree().get_nodes_in_group("empleados")
	for raiz in get_tree().root.get_children():
		var u := raiz.get_node_or_null("Untitled")
		if u:
			lista.append(u)
	if lista.is_empty():
		return
	var vivos := []
	for x in npcs:
		if is_instance_valid(x[0]):
			vivos.append(x)
	npcs = vivos
	for n in lista:
		var nodo := n as Node3D
		if nodo == null or not nodo.is_inside_tree() or not nodo.is_processing():
			continue
		var reg: Array = []
		for x in npcs:
			if x[0] == nodo:
				reg = x
		if reg.is_empty():
			reg = [nodo, nodo.global_position]
			npcs.append(reg)
			continue
		var pos := nodo.global_position
		var vel: Vector3 = (pos - reg[1]) / CADA_NPC
		reg[1] = pos
		vel.y = 0.0
		if vel.length() < 0.15 or vel.length() > 6.0:
			continue
		_npc_toca(nodo, pos, vel)


func _npc_toca(nodo: Node3D, pos: Vector3, vel: Vector3) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.7, 1.4, 0.7)
	q.shape = bs
	q.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.8, 0.0) + vel.normalized() * 0.12)
	q.collision_mask = 1
	var col = nodo.get("colision")
	if col is CollisionObject3D:
		q.exclude = [(col as CollisionObject3D).get_rid()]
	var vistos := {}
	for h in nodo.get_world_3d().direct_space_state.intersect_shape(q, 8):
		var obj = h["collider"]
		if vistos.has(obj):
			continue                     # varias formas del mismo cuerpo: una vez
		vistos[obj] = true
		var rb: RigidBody3D = null
		if obj is StaticBody3D and obj.has_meta("prop"):
			rb = Fisica.despertar_prop(obj)
		elif obj is RigidBody3D and obj.is_in_group(GRUPO) and not obj.has_meta("agarrado"):
			rb = obj
		if rb == null:
			continue
		var d := rb.global_position - pos
		d.y = 0.0
		var dir := (vel.normalized() * 0.7 + d.normalized() * 0.3).normalized()
		var objetivo := vel.length() * K_PERSONA * M_REF / (M_REF + rb.mass)
		var falta := objetivo - rb.linear_velocity.dot(dir)
		if falta <= 0.0:
			continue
		Fisica.despertar_columna(rb)
		var j := minf(falta * rb.mass, FUERZA_NPC * CADA_NPC)
		if OS.has_environment("DBG_FISICA"):
			print("[Activador] %s empuja %s (%s) j=%.1f" % [nodo.name, rb.name, rb.get_meta("perfil", "?"), j])
		var ab := Fisica.aabb_mundo(rb)
		var punto := rb.global_position + d.normalized() * -0.15
		punto.y = ab.position.y + minf(ALTURA_EMPUJE, ab.size.y * 0.5)
		rb.apply_impulse(dir * j, punto - rb.global_position)


func _destruccion(cb: Node) -> bool:
	if not is_instance_valid(destruccion):
		destruccion = cb.get_parent().get_node_or_null("Destruccion") if cb.get_parent() else null
	return destruccion != null


func _buscar_empujadores() -> void:
	empujadores.clear()
	for raiz in get_tree().root.get_children():
		var j = raiz.get("jugador")
		if j is CharacterBody3D:
			var d: Array = EMPUJADORES["jugador"]
			empujadores.append([j, d[0], d[1]])
		for nombre in EMPUJADORES:
			if nombre == "jugador":
				continue
			var n := raiz.get_node_or_null(nombre)
			if n is CharacterBody3D:
				var d: Array = EMPUJADORES[nombre]
				empujadores.append([n, d[0], d[1]])


func _revisar_pendientes() -> void:
	var quedan := []
	for par in pendientes:
		var cb = par[0]
		var c = par[1]
		if not is_instance_valid(cb) or not is_instance_valid(c):
			continue
		if c.has_meta("agarrado"):
			continue                     # lo volvieron a levantar: la excepción la maneja quien lo lleva
		if Fisica.aabb_mundo(cb).grow(0.05).intersects(Fisica.aabb_mundo(c)):
			quedan.append(par)
		else:
			Fisica.quitar_excepcion(cb, c)
	pendientes = quedan
