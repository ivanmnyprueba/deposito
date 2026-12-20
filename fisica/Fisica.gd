class_name Fisica
extends RefCounted
# Biblioteca de física de logística (cajas, palets, pilas). Todo estático:
# se usa como Fisica.crear_caja(...) desde cualquier script.
#
# Ver FISICA.md para los parámetros y cómo agregar un objeto nuevo.

const GRUPO := "fisica_logistica"      # todo objeto con física de logística
const CAPA_MUNDO := 1
const RUTA_PERFILES := "res://fisica/perfiles/"
const G := 9.8

# Medidas del palet estándar (1,2 x 1,0, alto 0,15)
const PALET_LARGO := 1.2
const PALET_ANCHO := 1.0
const PALET_ALTO := 0.15
const PALET_MASA_Y := 0.075   # centro de masa de la madera sola

# Caja de estiba estándar (4 por capa sobre el palet)
const CAJA_ESTIBA := Vector3(0.56, 0.29, 0.46)

## Multiplicadores globales (todo el juego). 1 = como dicen los perfiles.
static var mult_masa_global := 1.0
static var mult_amort_global := 1.0
static var mult_friccion_global := 1.0

static var _perfiles := {}
static var _activador: Node = null
static var _temporal: Node = null


# ---------- Perfiles ----------

## Carga un perfil por nombre (res://fisica/perfiles/<nombre>.tres). Cacheado.
static func perfil(nombre: String) -> PerfilFisico:
	if not _perfiles.has(nombre):
		var ruta := RUTA_PERFILES + nombre + ".tres"
		var p: PerfilFisico = load(ruta) if ResourceLoader.exists(ruta) else null
		if p == null:
			push_warning("Fisica: no existe el perfil %s, uso caja_mediana" % nombre)
			p = load(RUTA_PERFILES + "caja_mediana.tres")
		_perfiles[nombre] = p
	return _perfiles[nombre]


## Aplica masa, material, amortiguación y CCD de un perfil a cualquier RigidBody3D.
## masa_extra: kg que se suman (carga). mult: multiplicador de masa de la instancia.
static func aplicar(rb: RigidBody3D, p: PerfilFisico, mult := 1.0, masa_extra := 0.0) -> void:
	rb.mass = p.masa_final(mult * mult_masa_global) + masa_extra
	var mat := p.material()
	if mult_friccion_global != 1.0:
		mat = mat.duplicate()
		mat.friction *= mult_friccion_global
	rb.physics_material_override = mat
	rb.linear_damp = p.amort_lineal * p.mult_amort * mult_amort_global
	rb.angular_damp = p.amort_angular * p.mult_amort * mult_amort_global
	rb.continuous_cd = p.ccd
	rb.can_sleep = p.puede_dormir
	if not p.centro_masa_auto:
		fijar_centro(rb, p.centro_masa)
	rb.set_meta("perfil", p.nombre)


static func fijar_centro(rb: RigidBody3D, c: Vector3) -> void:
	rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	rb.center_of_mass = c


## Inercia de una caja maciza (para mult_inercia).
static func inercia_caja(m: float, t: Vector3) -> Vector3:
	return Vector3(t.y * t.y + t.z * t.z, t.x * t.x + t.z * t.z, t.x * t.x + t.y * t.y) * (m / 12.0)


# ---------- Preparar un ObjetoLogistico ----------

static func preparar(o: RigidBody3D) -> void:
	var p: PerfilFisico = o.get("perfil")
	if p == null:
		p = perfil("palet_vacio" if o.get("es_palet") else "caja_mediana")
		o.set("perfil", p)
	var es_palet: bool = o.get("es_palet")
	var tam: Vector3 = o.get("tamano")
	var c_masa: float = o.get("carga_masa")
	var c_alto: float = o.get("carga_alto")
	if es_palet:
		tam = Vector3(PALET_LARGO, PALET_ALTO + c_alto, PALET_ANCHO)
	var tiene_forma := false
	var tiene_malla := false
	for c in o.get_children():
		tiene_forma = tiene_forma or c is CollisionShape3D
		tiene_malla = tiene_malla or c is MeshInstance3D
	if o.get("forma_auto") and not tiene_forma:
		if es_palet:
			formas_palet(o, c_alto)
		else:
			forma_caja(o, tam)
	if o.get("malla_auto") and not tiene_malla:
		var mat: Material = o.get("material_malla")
		if es_palet:
			mallas_palet(o, mat, null)
		else:
			malla_caja(o, tam, mat)
	aplicar(o, p, float(o.get("mult_masa")), c_masa)
	if es_palet and c_masa > 0.0 and p.centro_masa_auto:
		var mb := o.mass - c_masa
		var y := (mb * PALET_MASA_Y + c_masa * (PALET_ALTO + c_alto * 0.5)) / o.mass
		fijar_centro(o, Vector3(0.0, y, 0.0))
	if p.mult_inercia != 1.0:
		o.inertia = inercia_caja(o.mass, tam) * p.mult_inercia
	o.set_meta("tam", tam)
	o.collision_layer = o.collision_layer if o.collision_layer != 0 else CAPA_MUNDO
	o.add_to_group(GRUPO)
	o.add_to_group("no_unir")       # que el Optimizador no lo una con lo fijo
	if es_palet:
		o.add_to_group("palets_fisicos")
	# Destruccion.gd: el montacargas lo empuja (o lo rompe si va muy rápido)
	if p.tipo_dest != "" and not o.has_meta("dest"):
		o.set_meta("dest", {"tipo": p.tipo_dest, "dureza": p.dureza, "masa": o.mass})
		o.add_to_group("destruibles")
	asegurar_activador(o)


# ---------- Formas y mallas ----------

static func forma_caja(rb: Node3D, tam: Vector3, pos := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	cs.shape = bs
	cs.position = pos
	rb.add_child(cs)
	return cs


## Palet: tabla de arriba + 3 patines (forma compuesta simple, 4 cajas).
## Si lleva carga unida (film/collar), una caja más con el bulto.
static func formas_palet(rb: Node3D, carga_alto := 0.0) -> void:
	forma_caja(rb, Vector3(PALET_LARGO, 0.04, PALET_ANCHO), Vector3(0.0, 0.13, 0.0))
	for sx in [-0.5, 0.0, 0.5]:
		forma_caja(rb, Vector3(0.1, 0.11, PALET_ANCHO), Vector3(sx, 0.055, 0.0))
	if carga_alto > 0.0:
		forma_caja(rb, Vector3(1.18, carga_alto, 0.98), Vector3(0.0, PALET_ALTO + carga_alto / 2.0, 0.0))


static func malla_caja(padre: Node3D, tam: Vector3, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


static func mallas_palet(p: Node3D, mat_tabla: Material, mat_patin: Material) -> void:
	malla_caja(p, Vector3(PALET_LARGO, 0.04, PALET_ANCHO), mat_tabla, Vector3(0.0, 0.13, 0.0))
	for sx in [-0.5, 0.0, 0.5]:
		malla_caja(p, Vector3(0.1, 0.11, PALET_ANCHO), mat_patin if mat_patin else mat_tabla, Vector3(sx, 0.055, 0.0))


# ---------- Crear objetos ----------

## Caja suelta con física. tf = transform en el mundo (centro de la caja).
static func crear_caja(padre: Node, tf: Transform3D, tam: Vector3, nombre_perfil := "caja_mediana", mat: Material = null) -> RigidBody3D:
	var o := ObjetoLogistico.new()
	o.perfil = perfil(nombre_perfil)
	o.tamano = tam
	o.material_malla = mat
	padre.add_child(o)
	o.global_transform = tf
	return o


## Palet vacío con física. tf = transform de la base (y = piso).
static func crear_palet(padre: Node, tf: Transform3D, mat_tabla: Material = null, mat_patin: Material = null) -> RigidBody3D:
	var o := ObjetoLogistico.new()
	o.perfil = perfil("palet_vacio")
	o.es_palet = true
	o.malla_auto = false
	mallas_palet(o, mat_tabla, mat_patin)
	padre.add_child(o)
	o.global_transform = tf
	return o


## Palet con carga unida (film/collar): un solo cuerpo, pesado, centro de masa
## a media altura de la carga. carga_masa en kg, alto en m.
static func crear_palet_cargado(padre: Node, tf: Transform3D, carga_masa: float, alto: float,
		mat_tabla: Material = null, mat_carga: Material = null) -> RigidBody3D:
	var o := ObjetoLogistico.new()
	o.perfil = perfil("palet_cargado")
	o.es_palet = true
	o.carga_masa = carga_masa
	o.carga_alto = alto
	o.malla_auto = false
	mallas_palet(o, mat_tabla, null)
	malla_caja(o, Vector3(1.18, alto, 0.98), mat_carga, Vector3(0.0, PALET_ALTO + alto / 2.0, 0.0))
	padre.add_child(o)
	o.global_transform = tf
	return o


## Apila cajas SUELTAS sobre un palet (cada una cae por su cuenta).
## desorden: desvío al azar en m (0 = perfecta; 0,08 = mal armada, inestable).
static func cargar_palet(palet: Node3D, capas: int, nombre_perfil := "caja_mediana",
		mats: Array = [], desorden := 0.0, rng: RandomNumberGenerator = null) -> Array:
	var res := []
	var padre := palet.get_parent()
	var y := PALET_ALTO + CAJA_ESTIBA.y / 2.0 + 0.003
	for i in capas:
		for sx in [-0.3, 0.3]:
			for sz in [-0.24, 0.24]:
				var off := Vector3(sx, y, sz)
				if desorden > 0.0 and rng:
					off += Vector3(rng.randf_range(-desorden, desorden), 0.0, rng.randf_range(-desorden, desorden))
				var tf := palet.global_transform * Transform3D(Basis.IDENTITY, off)
				var mat: Material = mats[(i + res.size()) % mats.size()] if not mats.is_empty() else null
				res.append(crear_caja(padre, tf, CAJA_ESTIBA, nombre_perfil, mat))
		y += CAJA_ESTIBA.y + 0.004
	return res


# ---------- Convertir palets del escenario (lo usa Destruccion.gd) ----------

## Un palet estático de Ampliacion pasó a RigidBody3D (Destruccion._a_dinamico).
## info = {"capas", "tipo"} (meta "fisica" que pone Ampliacion._palet).
## tipo 0 (cajas de cartón sueltas): el palet queda vacío y cada caja pasa a ser
##   su propio cuerpo (se caen por separado).
## tipo 1/2 (collar, film): un solo cuerpo pesado con el centro de masa de la carga.
static func convertir_palet(rb: RigidBody3D, info: Dictionary) -> Array:
	var capas := int(info.get("capas", 0))
	var tipo := int(info.get("tipo", 0))
	var alto := 0.3 * capas
	for c in rb.get_children():
		if c is CollisionShape3D:
			rb.remove_child(c)
			c.queue_free()
	var cajas := []
	var padre := rb.get_parent()
	if tipo == 0:
		formas_palet(rb, 0.0)
		aplicar(rb, perfil("palet_vacio"))
		for m in rb.get_children():
			if m is MeshInstance3D and m.has_meta("caja_estiba"):
				var tf: Transform3D = (m as Node3D).global_transform
				var tam: Vector3 = ((m as MeshInstance3D).mesh as BoxMesh).size
				var o := ObjetoLogistico.new()
				o.perfil = perfil("caja_mediana")
				o.tamano = tam
				o.malla_auto = false
				padre.add_child(o)
				o.global_transform = Transform3D(tf.basis.orthonormalized(), tf.origin)
				(m as Node).reparent(o, true)
				cajas.append(o)
	else:
		formas_palet(rb, alto)
		var p := perfil("palet_cargado")
		var carga := 110.0 * capas if tipo == 1 else 90.0 * capas
		aplicar(rb, p, 1.0, carga)
		var mb := rb.mass - carga
		fijar_centro(rb, Vector3(0.0, (mb * PALET_MASA_Y + carga * (PALET_ALTO + alto * 0.5)) / rb.mass, 0.0))
	rb.set_meta("tam", Vector3(PALET_LARGO, PALET_ALTO + (0.0 if tipo == 0 else alto), PALET_ANCHO))
	rb.add_to_group(GRUPO)
	rb.add_to_group("no_unir")
	rb.add_to_group("palets_fisicos")
	if rb.has_meta("dest"):
		var d: Dictionary = rb.get_meta("dest")
		d["masa"] = rb.mass
	asegurar_activador(rb)
	return cajas


# ---------- Props del escenario (sillas, conos, tachos, cajas sueltas...) ----------
# Un "prop" es un StaticBody3D normal (costo cero, no se simula) con meta "prop"
# = nombre del perfil. Cuando algo lo toca (jugador, empleado, montacargas,
# retráctil, una caja que le cae encima) se convierte en RigidBody3D con su
# perfil (Fisica.despertar_prop) y desde ahí es un objeto de logística más:
# se duerme solo y el ActivadorFisica lo congela si estás lejos.
# Origen del cuerpo: en el piso, al centro de la base (así el centro de masa
# del perfil se mide desde abajo).

## Crea un prop. piezas = [{"pos","tam","mat"}, ...]; opcional por pieza:
## "col": false (solo se ve), "malla": Mesh propia, "rot": Vector3 en grados,
## "forma": Shape3D propia (cilindro, etc.), "oculta": true (solo colisión).
## masa < 0 = la del perfil.
static func crear_prop(padre: Node, pos: Vector3, giro_y: float, nombre_perfil: String,
		piezas: Array, masa := -1.0) -> StaticBody3D:
	var cuerpo := StaticBody3D.new()
	cuerpo.position = pos
	cuerpo.rotation_degrees.y = giro_y
	padre.add_child(cuerpo)
	for pz: Dictionary in piezas:
		var pp: Vector3 = pz.get("pos", Vector3.ZERO)
		var tam: Vector3 = pz.get("tam", Vector3(0.3, 0.3, 0.3))
		if not pz.get("oculta", false):        # "oculta": solo colisión (envolvente)
			var mi: MeshInstance3D
			if pz.has("malla"):
				mi = MeshInstance3D.new()
				mi.mesh = pz["malla"]
				mi.material_override = pz.get("mat")
				mi.position = pp
				cuerpo.add_child(mi)
			else:
				mi = malla_caja(cuerpo, tam, pz.get("mat"), pp)
			if pz.has("rot"):
				mi.rotation_degrees = pz["rot"]
		if pz.get("col", true):
			var cs := CollisionShape3D.new()
			if pz.has("forma"):
				cs.shape = pz["forma"]
			else:
				var bs := BoxShape3D.new()
				bs.size = tam
				cs.shape = bs
			cs.position = pp
			if pz.has("rot"):
				cs.rotation_degrees = pz["rot"]
			cuerpo.add_child(cs)
	marcar_prop(cuerpo, nombre_perfil, masa)
	return cuerpo


## Marca un StaticBody3D que ya existe como prop (se despierta al tocarlo).
static func marcar_prop(cuerpo: StaticBody3D, nombre_perfil: String, masa := -1.0) -> void:
	var p := perfil(nombre_perfil)
	cuerpo.set_meta("prop", nombre_perfil)
	if masa > 0.0:
		cuerpo.set_meta("prop_masa", masa)
	var m := masa if masa > 0.0 else p.masa_final(mult_masa_global)
	if p.tipo_dest != "":
		cuerpo.set_meta("dest", {"tipo": p.tipo_dest, "dureza": p.dureza, "masa": m})
		cuerpo.add_to_group("destruibles")
	cuerpo.add_to_group("props")
	cuerpo.add_to_group("no_unir")      # el Optimizador no junta sus mallas
	asegurar_activador(cuerpo)          # el que lee los choques del jugador


## El prop pasa a tener física: RigidBody3D con su perfil, mismas piezas.
## Devuelve el cuerpo nuevo (o null si ya no existe).
static func despertar_prop(cuerpo: Node) -> RigidBody3D:
	if not is_instance_valid(cuerpo) or not cuerpo.is_inside_tree() or not cuerpo.has_meta("prop"):
		return null
	if cuerpo.has_meta("prop_rb"):
		var ya = cuerpo.get_meta("prop_rb")
		return ya if is_instance_valid(ya) else null
	var p := perfil(str(cuerpo.get_meta("prop")))
	var padre := cuerpo.get_parent()
	var tf := (cuerpo as Node3D).global_transform
	tf.basis = tf.basis.orthonormalized()
	var rb := RigidBody3D.new()
	rb.collision_layer = (cuerpo as CollisionObject3D).collision_layer
	rb.collision_mask = (cuerpo as CollisionObject3D).collision_mask
	padre.add_child(rb)
	rb.global_transform = tf
	for c in cuerpo.get_children():
		var t: Transform3D = c.transform if c is Node3D else Transform3D.IDENTITY
		cuerpo.remove_child(c)
		rb.add_child(c)
		if c is Node3D:
			(c as Node3D).transform = t
	aplicar(rb, p)
	if cuerpo.has_meta("prop_masa"):
		rb.mass = float(cuerpo.get_meta("prop_masa"))
	if p.mult_inercia != 1.0:
		rb.inertia = inercia_caja(rb.mass, aabb_mundo(rb).size) * p.mult_inercia
	for k in cuerpo.get_meta_list():
		if k != "prop_rb":
			rb.set_meta(k, cuerpo.get_meta(k))
	if rb.has_meta("dest"):
		var d: Dictionary = (rb.get_meta("dest") as Dictionary).duplicate()
		d["masa"] = rb.mass
		rb.set_meta("dest", d)
		rb.add_to_group("destruibles")
	rb.set_meta("tam", aabb_mundo(rb).size)
	rb.add_to_group(GRUPO)
	rb.add_to_group("no_unir")
	rb.add_to_group("props")
	cuerpo.set_meta("prop_rb", rb)
	cuerpo.remove_from_group("destruibles")
	cuerpo.remove_from_group("props")
	(cuerpo as CollisionObject3D).collision_layer = 0
	cuerpo.queue_free()
	asegurar_activador(rb)
	rb.sleeping = false
	return rb


# ---------- Despertar / congelar ----------

## Despierta un cuerpo (y lo descongela si lo congeló el Activador o Destruccion).
static func despertar(rb: RigidBody3D) -> void:
	if not is_instance_valid(rb) or rb.has_meta("agarrado"):
		return
	if rb.freeze:
		rb.freeze = false
		rb.remove_meta("congelado")
	rb.sleeping = false


## Despierta el cuerpo y todo lo que está apoyado encima (la columna entera),
## así nada queda flotando si se mueve el de abajo.
static func despertar_columna(rb: RigidBody3D, prof := 0) -> void:
	despertar(rb)
	if prof > 10:
		return
	for x in encima_de(rb, true):
		var b: RigidBody3D = despertar_prop(x) if x is StaticBody3D else x   # prop quieto arriba: pasa a tener física
		if b == null:
			continue
		if b.freeze or b.sleeping:
			despertar_columna(b, prof + 1)


## Cuerpos de logística apoyados arriba de rb (o tocándolo por arriba).
## con_props: también devuelve los props estáticos apoyados arriba (StaticBody3D).
static func encima_de(rb: RigidBody3D, con_props := false) -> Array:
	var res := []
	if not rb.is_inside_tree():
		return res
	var ab := aabb_mundo(rb)
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(ab.size.x + 0.06, 0.2, ab.size.z + 0.06)
	q.shape = bs
	q.transform = Transform3D(Basis.IDENTITY, Vector3(ab.get_center().x, ab.end.y + 0.06, ab.get_center().z))
	q.exclude = [rb.get_rid()]
	q.collision_mask = 0xFFFFFFFF
	for h in rb.get_world_3d().direct_space_state.intersect_shape(q, 24):
		var b = h["collider"]
		var ok: bool = (b is RigidBody3D and b.is_in_group(GRUPO)) or (con_props and b is StaticBody3D and b.has_meta("prop"))
		if ok and not res.has(b):
			if (b as Node3D).global_position.y > rb.global_position.y:
				res.append(b)
	return res


## Caja envolvente en el mundo de las formas del cuerpo.
static func aabb_mundo(rb: Node3D) -> AABB:
	var ab := AABB()
	var primero := true
	for c in rb.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var t: Vector3 = ((c as CollisionShape3D).shape as BoxShape3D).size
			var a := (c as Node3D).global_transform * AABB(-t / 2.0, t)
			ab = a if primero else ab.merge(a)
			primero = false
	if primero:
		ab = AABB(rb.global_position - Vector3(0.5, 0.0, 0.5), Vector3(1.0, 1.0, 1.0))
	return ab


# ---------- Trabar la carga en las horquillas ----------

## Al levantar un palet con física: las cajas sueltas de arriba viajan con él
## (si no, se quedarían en el aire). Devuelve la lista para soltarla después.
static func trabar_carga(palet: RigidBody3D) -> Array:
	var lista := []
	var pend := [palet]
	while not pend.is_empty() and lista.size() < 40:
		var b: RigidBody3D = pend.pop_front()
		for c in encima_de(b):
			if c != palet and not lista.has(c) and not c.has_meta("agarrado"):
				lista.append(c)
				pend.append(c)
	for c: RigidBody3D in lista:
		c.set_meta("agarrado", true)
		c.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		c.freeze = true
		c.reparent(palet, true)
	palet.set_meta("carga_trabada", lista)
	return lista


static func soltar_carga(palet: RigidBody3D) -> void:
	var lista: Array = palet.get_meta("carga_trabada", [])
	palet.remove_meta("carga_trabada")
	var padre := palet.get_parent()
	for c in lista:
		if not is_instance_valid(c):
			continue
		var rb := c as RigidBody3D
		rb.reparent(padre, true)
		rb.remove_meta("agarrado")
		rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		rb.freeze = false
		rb.sleeping = false


## Al apoyar un palet con física, el montacargas todavía lo tiene "adentro" de su
## caja de choque. Mantenemos la excepción de choque hasta que se separan (lo
## revisa el ActivadorFisica); si no, Jolt los separaría de golpe.
static func excepcion_hasta_separar(cb: PhysicsBody3D, cuerpos: Array) -> void:
	if not is_instance_valid(_activador):
		return
	var ya := cb.get_collision_exceptions()
	for c in cuerpos:
		if is_instance_valid(c):
			if not ya.has(c):
				cb.add_collision_exception_with(c)
			_activador.pendientes.append([cb, c])


## Quita una excepción de choque (todas las copias: Jolt permite repetidas).
static func quitar_excepcion(cb: PhysicsBody3D, c: PhysicsBody3D) -> void:
	for i in 4:
		if not cb.get_collision_exceptions().has(c):
			return
		cb.remove_collision_exception_with(c)


# ---------- Activador ----------

static func asegurar_activador(n: Node) -> void:
	if is_instance_valid(_activador):
		return
	if not n.is_inside_tree():
		# Todavía no está en el árbol (se arma en _ready): cuando entre
		if not n.tree_entered.is_connected(asegurar_activador.bind(n)):
			n.tree_entered.connect(asegurar_activador.bind(n), CONNECT_ONE_SHOT)
		return
	var raiz := n.get_tree().root
	_activador = raiz.get_node_or_null("ActivadorFisica")
	if _activador == null:
		_activador = load("res://fisica/ActivadorFisica.gd").new()
		_activador.name = "ActivadorFisica"
		raiz.add_child.call_deferred(_activador)


# ---------- Palets lógicos (nave / canal): física temporal ----------

## El nodo que simula los palets estáticos cuando hace falta (fisica/PaletTemporal.gd).
static func palet_temporal(n: Node) -> Node:
	if is_instance_valid(_temporal):
		return _temporal
	if n == null or not n.is_inside_tree():
		return null
	var raiz := n.get_tree().root
	_temporal = raiz.get_node_or_null("PaletTemporal")
	if _temporal == null:
		_temporal = load("res://fisica/PaletTemporal.gd").new()
		_temporal.name = "PaletTemporal"
		raiz.add_child(_temporal)
	return _temporal


## Un equipo (retráctil, montacargas) apoyó un palet estático. Si quedó en
## altura (rack, arriba de otro palet), cuando el equipo saca las uñas el palet
## se prueba con física: si está bien apoyado queda; si no, se cae.
static func palet_apoyado(p: Node3D, quien: Node3D) -> void:
	if p == null or not (p is StaticBody3D) or p.global_position.y < 0.3:
		return
	var t := palet_temporal(p)
	if t:
		t.soltado(p, quien)


## Golpe a un palet estático de la nave / del canal (lo empuja un equipo).
static func golpear_palet(p: Node3D, impulso: Vector3, punto: Vector3) -> void:
	var t := palet_temporal(p)
	if t:
		t.golpear(p, impulso, punto)


## Altura donde se apoyaría un palet si lo bajás (el punto más alto que toca
## su base, en toda la huella 1,2 x 1,0): piso, largueros de rack, otro palet,
## camión. -INF si no hay nada en 'bajada' m. excluir: RIDs a ignorar.
## (Con rayos sueltos se escapaba el larguero cuando el palet está corrido.)
static func apoyo_palet(p: Node3D, excluir: Array, bajada := 0.5) -> float:
	if not p.is_inside_tree():
		return -INF
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(PALET_LARGO - 0.04, 0.02, PALET_ANCHO - 0.04)
	q.shape = bs
	var b := p.global_transform.basis.orthonormalized()
	var arriba := 0.1
	q.transform = Transform3D(b, p.global_position + Vector3(0, arriba, 0))
	q.motion = Vector3(0, -bajada - arriba, 0)
	q.exclude = excluir
	q.collision_mask = CAPA_MUNDO
	var esp := p.get_world_3d().direct_space_state
	var r := esp.cast_motion(q)
	if r.is_empty() or r[0] >= 1.0:
		return -INF
	if r[0] <= 0.0:
		return p.global_position.y      # ya está tocando (se pasó un poquito): ahí
	# la cara de abajo de la caja de prueba toca algo en esta altura
	return p.global_position.y + arriba - 0.01 - (bajada + arriba) * float(r[0])
