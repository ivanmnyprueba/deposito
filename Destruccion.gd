extends Node3D
# Física y destrucción del escenario con el montacargas.
#
# Cómo funciona (pensado para no perder performance):
#  - Todo el escenario es estático (costo casi cero) hasta que el montacargas lo toca.
#  - Golpe suave  -> el objeto pasa a ser un RigidBody3D y se empuja.
#  - Golpe fuerte -> (velocidad >= dureza) se rompe en trozos.
#  - Los trozos viven en otra capa física: el jugador y el montacargas no se
#    traban con ellos, pero sí chocan contra el piso, las paredes y entre sí.
#  - Cuando un trozo se duerme se congela (queda como un objeto estático) y deja
#    de costar física. Hay un tope de trozos despiertos y un tope total: los
#    más viejos se borran. Quedan en el piso hasta que llega el tope.
#
# Para que algo sea destruible: Destr.marcar(cuerpo, tipo, dureza, masa)
#   tipos: "palet", "caja", "mueble", "pared", "puerta", "vidrio", "rack", "npc"

const MASA_MONTACARGAS := 900.0
const MAX_ACTIVOS := 40      # trozos despiertos simulándose a la vez
const MAX_TROZOS := 150      # trozos que quedan en el piso (los más viejos se borran)
const MAX_POR_OBJETO := 14   # trozos máximos que genera un solo objeto
const CAPA_MUNDO := 1
const CAPA_TROZOS := 2
const EMPUJABLES := ["palet", "caja", "mueble"]
# Los racks aguantan: hay que insistir (varios choques fuertes o empujar varios segundos)
const VIDA_RACK := 100.0
const GOLPE_RACK_MAX := 28.0   # lo máximo que le saca un solo choque

var rng := RandomNumberGenerator.new()
var trozos := []        # trozos sueltos, los más viejos primero
var vigilados := []     # cuerpos que pueden estar moviéndose
var mat_fisico: PhysicsMaterial
var t_limpieza := 0.0


# Marca un cuerpo estático como destruible (se puede llamar desde cualquier script)
static func marcar(cuerpo: Node, tipo: String, dureza := 3.0, masa := 20.0) -> void:
	cuerpo.set_meta("dest", {"tipo": tipo, "dureza": dureza, "masa": masa})
	cuerpo.add_to_group("destruibles")


func _ready() -> void:
	rng.seed = 777
	mat_fisico = PhysicsMaterial.new()
	mat_fisico.friction = 0.8
	mat_fisico.bounce = 0.1
	_preparar_npc()


func _process(delta: float) -> void:
	t_limpieza += delta
	if t_limpieza < 0.5:
		return
	t_limpieza = 0.0
	# Si hay demasiados cuerpos despiertos, congelamos los que ya casi se frenaron
	vigilados = vigilados.filter(func(r): return is_instance_valid(r))
	var despiertos := []
	for r in vigilados:
		var rb := r as RigidBody3D
		if not rb.freeze and not rb.sleeping and not rb.has_meta("agarrado"):
			despiertos.append(rb)
	var exceso := despiertos.size() - MAX_ACTIVOS
	for rb in despiertos:
		if exceso <= 0:
			break
		if (rb as RigidBody3D).linear_velocity.length() < 1.0:
			_congelar(rb)
			exceso -= 1


# ---------- Golpe del montacargas ----------

# Devuelve con qué fracción de la velocidad sigue el montacargas, o -1.0 si
# el objeto no hace nada especial (se comporta como una pared normal).
func golpe(cuerpo: Node, vel: Vector3, punto: Vector3) -> float:
	if not cuerpo.has_meta("dest") or cuerpo.has_meta("agarrado"):
		return -1.0
	var info: Dictionary = cuerpo.get_meta("dest")
	var tipo: String = info["tipo"]
	var masa: float = info["masa"]
	if tipo == "rack":
		return _dano_rack(cuerpo, vel, punto, masa)
	if vel.length() >= float(info["dureza"]):
		_romper(cuerpo, tipo, vel, punto)
		return clampf(MASA_MONTACARGAS / (MASA_MONTACARGAS + masa * 0.4), 0.55, 0.97)
	if tipo in EMPUJABLES:
		return _empujar(cuerpo, vel, masa, punto)
	return -1.0


# El rack se va dañando: cada choque fuerte y cada segundo empujando le resta vida.
# Se ve el daño: va quedando cada vez más inclinado. Al llegar a 0 se viene abajo.
func _dano_rack(cuerpo: Node, vel: Vector3, punto: Vector3, masa: float) -> float:
	var ahora := Time.get_ticks_msec() / 1000.0
	var v := vel.length()
	var dano := (6.0 + v * 3.0) * get_physics_process_delta_time()   # empuje sostenido
	if ahora - float(cuerpo.get_meta("t_ultimo", -10.0)) > 0.5:       # choque nuevo
		dano += minf(v * v * 1.5, GOLPE_RACK_MAX)
	cuerpo.set_meta("t_ultimo", ahora)
	var total := float(cuerpo.get_meta("dano", 0.0)) + dano
	cuerpo.set_meta("dano", total)
	var raiz := cuerpo.get_parent() as Node3D
	if total >= VIDA_RACK:
		_romper(cuerpo, "rack", vel, punto)
		return clampf(MASA_MONTACARGAS / (MASA_MONTACARGAS + masa * 0.4), 0.55, 0.97)
	# Inclinación progresiva (hasta ~3,5°) en la dirección del empuje
	if raiz != null:
		if not raiz.has_meta("base0"):
			raiz.set_meta("base0", raiz.transform.basis)
		var dir := Vector3(vel.x, 0.0, vel.z).normalized()
		var eje := Vector3.UP.cross(dir)
		if eje.length() > 0.01:
			var base0: Basis = raiz.get_meta("base0")
			var ang := deg_to_rad(3.5) * (total / VIDA_RACK)
			raiz.transform.basis = Basis(eje.normalized(), ang) * base0
	return -1.0


func _empujar(cuerpo: Node, vel: Vector3, masa: float, punto := Vector3.INF) -> float:
	var rb: RigidBody3D = null
	if cuerpo is RigidBody3D:
		rb = cuerpo as RigidBody3D
	elif cuerpo is StaticBody3D:
		rb = _a_dinamico(cuerpo as StaticBody3D)
		_soltar_encima(cuerpo as Node3D)
	if rb == null:
		return -1.0
	_despertar(rb)
	if rb.is_in_group(Fisica.GRUPO):
		return _empujar_logistico(rb, vel, punto)
	# Llevamos al objeto hasta ~80% de la velocidad del montacargas (sin acumular impulsos)
	var objetivo := Vector3(vel.x, 0.0, vel.z) * 0.8
	var actual := Vector3(rb.linear_velocity.x, 0.0, rb.linear_velocity.z)
	var falta := objetivo - actual
	if falta.dot(objetivo) > 0.0:
		rb.apply_central_impulse(falta * rb.mass)
	return MASA_MONTACARGAS / (MASA_MONTACARGAS + masa)


# Cajas y palets con física de logística (fisica/): el empujón depende de la masa
# real (lo liviano sale más rápido que el montacargas, lo pesado apenas acompaña)
# y se aplica en el punto de contacto: si lo agarrás de la punta, gira.
func _empujar_logistico(rb: RigidBody3D, vel: Vector3, punto: Vector3) -> float:
	var m := rb.mass
	var factor := clampf(1.5 * MASA_MONTACARGAS / (MASA_MONTACARGAS + m), 0.35, 1.25)
	var objetivo := Vector3(vel.x, 0.0, vel.z) * factor
	var actual := Vector3(rb.linear_velocity.x, 0.0, rb.linear_velocity.z)
	var falta := objetivo - actual
	if falta.dot(objetivo) > 0.0:
		var desde := Vector3.ZERO
		if punto != Vector3.INF:
			var ab := Fisica.aabb_mundo(rb)
			desde = punto
			desde.y = clampf(punto.y, ab.position.y + 0.05, minf(ab.end.y - 0.02, ab.position.y + 0.5))
			desde -= rb.global_position
		rb.apply_impulse(falta * m, desde)
	return MASA_MONTACARGAS / (MASA_MONTACARGAS + m)


func _romper(cuerpo: Node, tipo: String, vel: Vector3, punto: Vector3) -> void:
	match tipo:
		"rack":
			_colapsar_rack(cuerpo as StaticBody3D, vel)
		"npc":
			_desmembrar(cuerpo, vel)
		_:
			var visuales := _visuales_de(cuerpo)
			_apagar(cuerpo)
			if cuerpo is Node3D:
				_soltar_encima(cuerpo as Node3D)
			_fragmentar(visuales, vel, punto)
			_quitar(cuerpo, tipo)


# ---------- Helpers de cuerpos y visuales ----------

# Las mallas que se ven de un cuerpo. Puede ser su padre (como en _solido) o sus hijos.
func _visuales_de(cuerpo: Node) -> Array:
	var res := []
	var padre := cuerpo.get_parent()
	if padre is MeshInstance3D:
		res.append(padre)
	_recoger_mallas(cuerpo, res)
	return res


func _recoger_mallas(n: Node, res: Array) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			res.append(c)
		_recoger_mallas(c, res)


# Apaga las colisiones al instante, así el montacargas ya no se traba
func _apagar(cuerpo: Node) -> void:
	for c in cuerpo.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	cuerpo.remove_from_group("palets")
	cuerpo.remove_from_group("destruibles")
	cuerpo.remove_meta("dest")


func _quitar(cuerpo: Node, tipo: String) -> void:
	var raiz: Node = cuerpo
	if cuerpo.get_parent() is MeshInstance3D:
		raiz = cuerpo.get_parent()
	# Una puerta rota ya no se puede abrir: la sacamos de la lista de puertas
	if tipo == "puerta" and raiz.get_parent() != null:
		var main := get_parent()
		if main.has_method("quitar_puerta"):
			main.quitar_puerta(raiz.get_parent())
		raiz.get_parent().queue_free()
	else:
		raiz.queue_free()


# Los palets que estaban apilados encima de este caen
func _soltar_encima(base: Node3D) -> void:
	var p := base.global_position
	for n in get_tree().get_nodes_in_group("palets"):
		if n == base or not (n is StaticBody3D):
			continue
		var q := (n as Node3D).global_position
		if q.y > p.y + 0.4 and absf(q.x - p.x) < 0.9 and absf(q.z - p.z) < 0.9:
			_a_dinamico(n as StaticBody3D)


# Convierte un cuerpo estático en uno con física (para empujarlo)
func _a_dinamico(cuerpo: StaticBody3D) -> RigidBody3D:
	if cuerpo.has_meta("prop"):
		return Fisica.despertar_prop(cuerpo)   # Hark: props con perfil (fisica/)
	if not cuerpo.has_meta("dest"):
		return null
	var info: Dictionary = cuerpo.get_meta("dest")
	var tf := cuerpo.global_transform
	tf.basis = tf.basis.orthonormalized()
	var rb := RigidBody3D.new()
	rb.mass = float(info["masa"])
	rb.collision_layer = CAPA_MUNDO
	rb.collision_mask = CAPA_MUNDO
	rb.physics_material_override = mat_fisico
	rb.can_sleep = true
	rb.linear_damp = 0.3
	rb.angular_damp = 0.8
	add_child(rb)
	rb.global_transform = tf

	var formas := []
	var otros := []
	for c in cuerpo.get_children():
		if c is CollisionShape3D:
			formas.append(c)
		else:
			otros.append(c)
	for cs in formas:
		(cs as Node).reparent(rb, true)
	for o in otros:
		(o as Node).reparent(rb, true)
	# Caso _solido: el cuerpo cuelga de su malla; la malla pasa a ser parte del nuevo cuerpo
	var padre := cuerpo.get_parent()
	if padre is MeshInstance3D:
		cuerpo.get_parent().remove_child(cuerpo)
		(padre as Node).reparent(rb, true)
	rb.set_meta("dest", info)
	rb.add_to_group("destruibles")
	if cuerpo.is_in_group("palets"):
		rb.add_to_group("palets")
	# Palets con perfil de logística: masa y centro de masa reales, cajas sueltas
	if cuerpo.has_meta("fisica"):
		Fisica.convertir_palet(rb, cuerpo.get_meta("fisica"))
	cuerpo.queue_free()
	_vigilar(rb)
	return rb


func _vigilar(rb: RigidBody3D) -> void:
	vigilados.append(rb)
	rb.sleeping_state_changed.connect(_al_cambiar_sueno.bind(rb))


func _al_cambiar_sueno(rb: RigidBody3D) -> void:
	# Los de logística no se congelan al dormirse (si no, no reaccionan a lo que les cae
	# encima): dormidos ya no cuestan, y el ActivadorFisica los congela si estás lejos.
	if is_instance_valid(rb) and rb.sleeping and not rb.is_in_group(Fisica.GRUPO):
		_congelar.call_deferred(rb)


# Un cuerpo dormido se congela: queda como un objeto estático y no cuesta física
func _congelar(rb: RigidBody3D) -> void:
	if not is_instance_valid(rb) or rb.has_meta("agarrado"):
		return
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	rb.freeze = true


func _despertar(rb: RigidBody3D) -> void:
	if rb.is_in_group(Fisica.GRUPO):
		Fisica.despertar_columna(rb)    # lo de arriba se despierta también (nada flota)
		return
	if rb.freeze and not rb.has_meta("agarrado"):
		rb.freeze = false
	rb.sleeping = false


# ---------- Trozos ----------

# Parte las mallas (cajas) en trozos con física. Las cajas grandes se dividen en 2 o 3 por eje.
func _fragmentar(visuales: Array, vel: Vector3, punto: Vector3) -> void:
	var lista := []
	for v in visuales:
		var m := v as MeshInstance3D
		if m == null or m.mesh == null or not m.is_inside_tree():
			continue
		# Lo transparente (film) no se rompe, salvo el vidrio
		var mat := m.material_override
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			if not m.has_meta("vidrio"):
				continue
		var tf := m.global_transform
		# Cajas normales, o mallas unidas por el Optimizador (usamos su caja envolvente)
		var tam_real: Vector3
		var desvio := Vector3.ZERO
		if m.mesh is BoxMesh:
			tam_real = (m.mesh as BoxMesh).size
		else:
			var ab := m.mesh.get_aabb()
			tam_real = ab.size
			desvio = ab.get_center()
		var escala := tf.basis.get_scale()
		var base := tf.basis.orthonormalized()
		var n := Vector3i(1, 1, 1)
		for eje in 3:
			var largo: float = tam_real[eje] * escala[eje]
			n[eje] = clampi(int(round(largo / 0.7)), 1, 3)
		var paso := Vector3(tam_real.x / n.x, tam_real.y / n.y, tam_real.z / n.z)
		for ix in n.x:
			for iy in n.y:
				for iz in n.z:
					var c := Vector3(
						-tam_real.x / 2.0 + paso.x * (ix + 0.5),
						-tam_real.y / 2.0 + paso.y * (iy + 0.5),
						-tam_real.z / 2.0 + paso.z * (iz + 0.5)) + desvio
					lista.append({"pos": tf * c, "basis": base, "tam": paso * escala, "mat": mat})
	lista.shuffle()
	if lista.size() > MAX_POR_OBJETO:
		lista.resize(MAX_POR_OBJETO)
	for t in lista:
		_trozo(t["pos"], t["basis"], t["tam"], t["mat"], vel, punto)


func _trozo(pos: Vector3, base: Basis, tam: Vector3, mat: Material, vel: Vector3, punto: Vector3) -> void:
	var rb := RigidBody3D.new()
	rb.collision_layer = CAPA_TROZOS
	rb.collision_mask = CAPA_MUNDO | CAPA_TROZOS
	rb.physics_material_override = mat_fisico
	rb.mass = clampf(tam.x * tam.y * tam.z * 400.0, 0.5, 40.0)
	rb.linear_damp = 0.1
	rb.angular_damp = 0.8
	rb.can_sleep = true
	add_child(rb)
	rb.global_transform = Transform3D(base, pos)

	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam.max(Vector3(0.06, 0.06, 0.06))
	cs.shape = bs
	rb.add_child(cs)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rb.add_child(mi)

	var salida := (pos - punto)
	salida.y = 0.0
	salida = salida.normalized() * rng.randf_range(0.3, 1.5)
	rb.linear_velocity = vel * rng.randf_range(0.25, 0.6) + salida \
		+ Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.5, 2.5), rng.randf_range(-1.0, 1.0))
	rb.angular_velocity = Vector3(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
	_registrar_trozo(rb)


func _registrar_trozo(rb: RigidBody3D) -> void:
	trozos.append(rb)
	_vigilar(rb)
	# Tope total: se borran los más viejos
	while trozos.size() > MAX_TROZOS:
		var viejo = trozos.pop_front()
		if is_instance_valid(viejo):
			viejo.queue_free()


# ---------- Racks ----------

# El rack se cae: las cajas salen despedidas y la estructura vuelca como un solo cuerpo
func _colapsar_rack(cuerpo: StaticBody3D, vel: Vector3) -> void:
	var raiz := cuerpo.get_parent() as Node3D
	var carga := []
	var estructura := []
	for c in raiz.get_children():
		if c is MeshInstance3D:
			if c.has_meta("carga"):
				carga.append(c)
			else:
				estructura.append(c)
		elif c is Node3D and c != cuerpo:
			estructura.append(c)   # la placa con la letra cae con el rack
	_apagar(cuerpo)
	var punto := raiz.global_position
	_fragmentar(carga, vel, punto)

	var tf := raiz.global_transform
	var rb := RigidBody3D.new()
	rb.mass = 250.0
	rb.collision_layer = CAPA_TROZOS
	rb.collision_mask = CAPA_MUNDO | CAPA_TROZOS
	rb.physics_material_override = mat_fisico
	rb.can_sleep = true
	rb.linear_damp = 0.2
	rb.angular_damp = 0.8
	add_child(rb)
	rb.global_transform = Transform3D(tf.basis.orthonormalized(), tf.origin)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 3.2, 2.4)
	cs.shape = bs
	cs.position.y = 1.6
	rb.add_child(cs)
	for mi in estructura:
		(mi as Node).reparent(rb, true)
	var dir := Vector3(vel.x, 0.0, vel.z).normalized()
	rb.apply_impulse(dir * 900.0, Vector3(0.0, 2.6, 0.0))
	_registrar_trozo(rb)
	raiz.queue_free()


# ---------- El empleado (NPC) ----------

# NPC.gd ya le arma una cápsula (AnimatableBody3D) que lo sigue mientras camina.
# Acá solo la marcamos como destruible.
func _preparar_npc() -> void:
	var lista: Array = get_tree().get_nodes_in_group("empleados")
	var orig := get_parent().get_node_or_null("Untitled")
	if orig:
		lista.append(orig)
	for npc in lista:
		var col = npc.get("colision")
		if col == null:
			continue
		marcar(col, "npc", 1.2, 80.0)
		(col as Node).set_meta("modelo", npc)


# El empleado se desarma por articulaciones: cabeza, torso, brazos y piernas.
func _desmembrar(cuerpo: Node, vel: Vector3) -> void:
	var npc := cuerpo.get_meta("modelo") as Node3D
	if not is_instance_valid(npc):
		return
	npc.set_process(false)
	npc.set_physics_process(false)
	var articulaciones := []
	for nombre in ["cuerpo", "torso", "cabeza", "hombro_i", "hombro_d", "codo_i", "codo_d",
			"cadera_i", "cadera_d", "rodilla_i", "rodilla_d"]:
		var j = npc.get(nombre)
		if j is Node3D:
			articulaciones.append(j)
	_apagar(cuerpo)
	var punto := (cuerpo as Node3D).global_position
	var base := npc.global_transform.basis.orthonormalized()
	for j: Node3D in articulaciones:
		var mallas := []
		for m in j.get_children():
			if m is MeshInstance3D:
				mallas.append(m)
		if mallas.is_empty():
			continue
		# Caja envolvente en el mundo
		var mn := Vector3(INF, INF, INF)
		var mx := Vector3(-INF, -INF, -INF)
		for m: MeshInstance3D in mallas:
			var ab := m.get_aabb()
			for k in 8:
				var esq := ab.position + Vector3(ab.size.x * (k & 1), ab.size.y * ((k >> 1) & 1), ab.size.z * ((k >> 2) & 1))
				var w := m.global_transform * esq
				mn = mn.min(w)
				mx = mx.max(w)
		var tam := (mx - mn).max(Vector3(0.1, 0.1, 0.1))
		var centro := (mn + mx) / 2.0
		var rb := RigidBody3D.new()
		rb.collision_layer = CAPA_TROZOS
		rb.collision_mask = CAPA_MUNDO | CAPA_TROZOS
		rb.physics_material_override = mat_fisico
		rb.can_sleep = true
		rb.linear_damp = 0.15
		rb.angular_damp = 0.8
		rb.mass = clampf(tam.x * tam.y * tam.z * 500.0, 1.0, 40.0)
		add_child(rb)
		rb.global_transform = Transform3D(Basis.IDENTITY, centro)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = tam * 0.8
		cs.shape = bs
		rb.add_child(cs)
		for m in mallas:
			(m as Node).reparent(rb, true)
		var salida := (centro - punto)
		salida.y = 0.0
		rb.linear_velocity = vel * rng.randf_range(0.3, 0.7) + salida.normalized() * rng.randf_range(0.5, 2.0) \
			+ Vector3(0.0, rng.randf_range(1.0, 3.0), 0.0)
		rb.angular_velocity = Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		_registrar_trozo(rb)
	npc.queue_free()
