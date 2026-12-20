extends Node
# Física temporal de los palets "lógicos" (los de la nave alta y los del canal
# de Tareas). Esos palets son StaticBody3D porque los usan el retráctil, los
# elevadoristas, los pickers y los pedidos. Para no romper nada de eso, NO los
# convertimos: cuando hace falta física (lo apoyaste en un rack, lo golpeaste)
# creamos un cuerpo "doble" (RigidBody3D) en el mismo lugar, el palet estático
# apaga su colisión y lo sigue cuadro a cuadro.
#   - Si el doble se asienta derecho → el palet vuelve a ser estático ahí
#     (costo cero) y el doble se borra. El palet es el MISMO nodo: nadie se entera.
#   - Si se inclina o cae → el palet se CAYÓ: sus mallas pasan al doble, el
#     estático se borra (sale del grupo "palets": pickers, pedidos y
#     elevadoristas ya lo ignoran). Cartón (carga suelta): cada caja cae por su
#     cuenta. Film / bidones / cajón: cae como un solo bloque.
# Lo crea solo Fisica.palet_temporal(); cuelga de la raíz del árbol.
# Sin dobles activos no corre nada (physics_process apagado).

const INCLINACION_CAIDA := deg_to_rad(9.0)   # más que esto = se cayó
const BAJADA_CAIDA := 0.18                   # m que baja = se cayó
const T_MAX := 6.0                           # s como mucho simulando
const MAX_CAJAS := 24                        # cajas sueltas al desarmarse
const MASA_BASE := 25.0                      # kg de la madera
# kg por metro de alto de carga, según el tipo
const KG_POR_M := {"suelta": 160.0, "bloque": 300.0, "bidones": 450.0, "cajon": 360.0}
const CAPA := 1

var temporales: Array = []   # {p, rb, padre, capa, t, quieto, y0, code, forma_carga, alto}
var pendientes: Array = []   # [palet, quien] esperando que el equipo saque las uñas


func _ready() -> void:
	set_physics_process(false)


# ---------- API (por Fisica) ----------

## El equipo apoyó un palet estático en altura: cuando saque las uñas, física.
func soltado(p: Node3D, quien: Node3D) -> void:
	if not _apto(p):
		return
	for x in pendientes:
		if x[0] == p:
			return
	p.set_meta("en_prueba", true)       # Nave.slot_de no lo da por ubicado hasta que se asiente
	pendientes.append([p, quien])
	set_physics_process(true)


## Golpe a un palet estático (o a su doble): impulso en el mundo, en el punto.
func golpear(p: Node3D, impulso: Vector3, punto: Vector3) -> void:
	var t := _buscar(p)
	if t.is_empty():
		if not _apto(p):
			return
		t = _iniciar(p)
		if t.is_empty():
			return
	var rb: RigidBody3D = t["rb"]
	rb.sleeping = false
	rb.apply_impulse(impulso, punto - rb.global_position)


## ¿Este palet (estático) o doble está simulándose ahora?
func activo(p: Node) -> bool:
	return not _buscar(p).is_empty()


# ---------- Interno ----------

func _apto(p: Node) -> bool:
	return is_instance_valid(p) and p is StaticBody3D and p.is_inside_tree() \
		and p.is_in_group("palets") and not p.has_meta("fisica") and p.has_node("Col")


func _buscar(p: Node) -> Dictionary:
	for t in temporales:
		if t["p"] == p or t["rb"] == p:
			return t
	return {}


func _tipo_carga(p: Node) -> String:
	return str(p.get_meta("carga_tipo", "bloque"))


func _iniciar(p: StaticBody3D) -> Dictionary:
	var alto := float(p.get_meta("alto", 1.0))
	var h := maxf(0.0, alto - Fisica.PALET_ALTO)
	var rb := RigidBody3D.new()
	rb.name = "Doble_" + str(p.name)
	rb.collision_layer = CAPA
	rb.collision_mask = CAPA
	p.get_parent().add_child(rb)
	var tf := p.global_transform
	tf.basis = tf.basis.orthonormalized()
	rb.global_transform = tf
	Fisica.formas_palet(rb, 0.0)
	var forma: CollisionShape3D = null
	if h > 0.05:
		forma = Fisica.forma_caja(rb, Vector3(1.12, h, 0.94), Vector3(0.0, Fisica.PALET_ALTO + h / 2.0, 0.0))
	var carga := h * float(KG_POR_M.get(_tipo_carga(p), 300.0))
	Fisica.aplicar(rb, Fisica.perfil("palet_cargado"))
	rb.mass = MASA_BASE + carga
	Fisica.fijar_centro(rb, Vector3(0.0, (MASA_BASE * Fisica.PALET_MASA_Y + carga * (Fisica.PALET_ALTO + h * 0.5)) / rb.mass, 0.0))
	rb.add_to_group("no_unir")
	rb.set_meta("doble_de", p)
	var t := {"p": p, "rb": rb, "padre": p.get_parent(), "capa": p.collision_layer, "t": 0.0,
		"quieto": 0.0, "y0": tf.origin.y, "forma_carga": forma, "alto": h}
	var nave := _nave(p)
	t["code"] = ""
	if nave:
		p.remove_meta("en_prueba")
		t["code"] = nave.slot_de(p)
	p.set_meta("en_prueba", true)
	p.collision_layer = 0
	temporales.append(t)
	set_physics_process(true)
	if OS.has_environment("DBG_FISICA"):
		print("[PaletTemporal] inicia ", p.name, " en ", t["code"], " y0=", t["y0"], " masa=", rb.mass)
	return t


func _physics_process(delta: float) -> void:
	_revisar_pendientes()
	for t in temporales.duplicate():
		var p = t["p"]
		var rb: RigidBody3D = t["rb"]
		if not is_instance_valid(rb):
			temporales.erase(t)
			continue
		# Alguien lo levantó (retráctil, elevadorista) o lo borró: se cancela
		if not is_instance_valid(p) or p.get_parent() != t["padre"]:
			if is_instance_valid(p):
				p.remove_meta("en_prueba")
			rb.queue_free()
			temporales.erase(t)
			continue
		(p as Node3D).global_transform = rb.global_transform
		t["t"] += delta
		var incl := rb.global_transform.basis.y.angle_to(Vector3.UP)
		var bajo: float = float(t["y0"]) - rb.global_position.y
		if incl > INCLINACION_CAIDA or bajo > BAJADA_CAIDA:
			_caer(t)
			continue
		var quieto := rb.sleeping or (rb.linear_velocity.length() < 0.04 and rb.angular_velocity.length() < 0.06)
		t["quieto"] = float(t["quieto"]) + delta if quieto else 0.0
		if (t["t"] > 0.35 and t["quieto"] > 0.3) or t["t"] > T_MAX:
			_asentar(t)
	if temporales.is_empty() and pendientes.is_empty():
		set_physics_process(false)


func _revisar_pendientes() -> void:
	for x in pendientes.duplicate():
		var p = x[0]
		var q = x[1]
		if not is_instance_valid(p) or not is_instance_valid(q) or not p.is_in_group("palets"):
			pendientes.erase(x)
			continue
		# Lo volvieron a levantar: se cancela
		if q.get("palet") == p or q.get("carga") == p or p.get_parent() != q.get_parent():
			p.remove_meta("en_prueba")
			pendientes.erase(x)
			continue
		# Las uñas todavía adentro: el palet descansa en ellas
		if q.get("dentro") == p or _se_tocan(q, p):
			continue
		pendientes.erase(x)
		p.remove_meta("en_prueba")
		if not _buscar(p).is_empty():
			continue
		_iniciar(p)


# ¿Las cajas de choque (activas) del equipo tocan el palet?
func _se_tocan(q: Node, p: Node3D) -> bool:
	var ap := Fisica.aabb_mundo(p).grow(0.04)
	for c in q.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.disabled or not (cs.shape is BoxShape3D):
			continue
		var t: Vector3 = (cs.shape as BoxShape3D).size
		if (cs.global_transform * AABB(-t / 2.0, t)).intersects(ap):
			return true
	return false


# Se asentó derecho: vuelve a ser estático (el mismo nodo) y se borra el doble
func _asentar(t: Dictionary) -> void:
	if OS.has_environment("DBG_FISICA"):
		print("[PaletTemporal] asienta ", t["p"].name, " t=", t["t"], " pos=", t["rb"].global_position)
	var p: StaticBody3D = t["p"]
	var rb: RigidBody3D = t["rb"]
	var tf := rb.global_transform
	if tf.basis.y.angle_to(Vector3.UP) < deg_to_rad(2.0):
		tf.basis = Basis(Vector3.UP, tf.basis.get_euler().y)   # derecho: solo el giro
	p.global_transform = tf
	p.collision_layer = int(t["capa"]) if int(t["capa"]) != 0 else CAPA
	p.remove_meta("en_prueba")
	rb.queue_free()
	temporales.erase(t)


# Se cayó: las mallas pasan al doble, que queda como objeto de logística
func _caer(t: Dictionary) -> void:
	temporales.erase(t)
	if OS.has_environment("DBG_FISICA"):
		print("[PaletTemporal] SE CAE ", t["p"].name, " t=", t["t"])
	var p: StaticBody3D = t["p"]
	var rb: RigidBody3D = t["rb"]
	var nave := _nave(p)
	for c in p.get_children():
		if c is MeshInstance3D or c is Label3D:
			(c as Node).reparent(rb, true)
	for k in ["sku", "producto", "nave", "pedido", "carga_tipo"]:
		if p.has_meta(k):
			rb.set_meta(k, p.get_meta(k))
	var malla_carga = p.get_meta("malla_carga") if p.has_meta("malla_carga") else null
	p.remove_from_group("palets")
	p.collision_layer = 0
	p.queue_free()
	rb.remove_meta("doble_de")
	rb.set_meta("caido", true)
	rb.set_meta("perfil", "palet_cargado")
	rb.set_meta("tam", Vector3(Fisica.PALET_LARGO, Fisica.PALET_ALTO + float(t["alto"]), Fisica.PALET_ANCHO))
	rb.set_meta("dest", {"tipo": "palet", "dureza": 3.4, "masa": rb.mass})
	rb.add_to_group("destruibles")
	rb.add_to_group(Fisica.GRUPO)
	rb.add_to_group("palets_caidos")
	rb.add_to_group("palets_fisicos")
	var cajas := 0
	var t0 := Time.get_ticks_usec()
	if _tipo_carga(rb) == "suelta":
		cajas = _desarmar(rb, t, malla_carga)
	var t1 := Time.get_ticks_usec()
	Fisica.asegurar_activador(rb)
	if nave and nave.has_method("palet_caido"):
		nave.palet_caido(str(t["code"]), rb, cajas)
	if OS.has_environment("DBG_FISICA"):
		print("[PaletTemporal] desarmar %.1f ms, aviso %.1f ms" % [(t1 - t0) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0])


# Cartón: el palet queda vacío y cada caja es su propio cuerpo (con la
# velocidad que traía el palet en ese punto).
func _desarmar(rb: RigidBody3D, t: Dictionary, malla_carga) -> int:
	var padre := rb.get_parent()
	var v := rb.linear_velocity
	var w := rb.angular_velocity
	var nuevas: Array = []
	# Palets de Tareas: cajas de verdad (meta caja_estiba)
	for m in rb.get_children():
		if m is MeshInstance3D and m.has_meta("caja_estiba") and nuevas.size() < MAX_CAJAS:
			var tf: Transform3D = (m as Node3D).global_transform
			var o := ObjetoLogistico.new()
			o.perfil = Fisica.perfil("caja_mediana")
			o.tamano = ((m as MeshInstance3D).mesh as BoxMesh).size
			o.malla_auto = false
			padre.add_child(o)
			o.global_transform = Transform3D(tf.basis.orthonormalized(), tf.origin)
			(m as Node).reparent(o, true)
			nuevas.append(o)
	# Palets de la nave: una sola malla de carga → la partimos en cajas
	if nuevas.is_empty() and malla_carga is MeshInstance3D and is_instance_valid(malla_carga) and (malla_carga as MeshInstance3D).visible:
		var mc := malla_carga as MeshInstance3D
		var h: float = float(t["alto"])
		var capas := clampi(int(round(h / 0.29)), 1, MAX_CAJAS / 4)
		var hc := h / capas
		for i in capas:
			for sx in [-0.28, 0.28]:
				for sz in [-0.235, 0.235]:
					var loc := Transform3D(Basis.IDENTITY, Vector3(sx, Fisica.PALET_ALTO + hc * (i + 0.5), sz))
					nuevas.append(Fisica.crear_caja(padre, rb.global_transform * loc,
						Vector3(0.55, hc - 0.012, 0.46), "caja_mediana", mc.material_override))
		mc.queue_free()
	if nuevas.is_empty():
		return 0
	# El doble queda como palet vacío
	if is_instance_valid(t["forma_carga"]):
		(t["forma_carga"] as Node).queue_free()
		rb.remove_child(t["forma_carga"])
	Fisica.aplicar(rb, Fisica.perfil("palet_vacio"))
	rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	rb.center_of_mass = Vector3(0.0, Fisica.PALET_MASA_Y, 0.0)
	rb.set_meta("tam", Vector3(Fisica.PALET_LARGO, Fisica.PALET_ALTO, Fisica.PALET_ANCHO))
	(rb.get_meta("dest") as Dictionary)["masa"] = rb.mass
	for o: RigidBody3D in nuevas:
		o.linear_velocity = v + w.cross(o.global_position - rb.global_position)
		o.angular_velocity = w
		o.sleeping = false
	return nuevas.size()


func _nave(p: Node) -> Node:
	var padre := p.get_parent()
	return padre.get_node_or_null("Nave") if padre else null
