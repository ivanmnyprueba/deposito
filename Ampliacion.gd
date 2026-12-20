extends Node3D
# Amplía el depósito hacia la derecha (este): 2 pasillos más con racks,
# palets que se mueven con el montacargas (tecla G) y una senda peatonal.
# Look basado en el depósito real: piso epoxi azul con líneas amarillas,
# racks con largueros naranjas, palets con film / collares de madera,
# carteles colgantes, zona de lubricantes y puerta de emergencia al fondo.

const LARGO := 30.0
const ALTO := 4.0
const X0 := 3.5      # hasta acá llegaba el depósito original
const X1 := 15.7     # nueva pared del fondo (este); pasillos de ~5 m
const PUERTA_Z := -13.4   # la senda peatonal termina en la puerta de emergencia
const Destr := preload("res://Destruccion.gd")   # física y destrucción

var rng := RandomNumberGenerator.new()
var mc: CharacterBody3D          # el montacargas
var carga: PhysicsBody3D = null  # palet que llevás en las horquillas
var aviso: Label
var n_palet := 0

var mat_piso: StandardMaterial3D
var mat_parche: StandardMaterial3D
var mat_linea: StandardMaterial3D
var mat_pared: StandardMaterial3D
var mat_zocalo: StandardMaterial3D
var mat_costilla: StandardMaterial3D
var mat_techo: StandardMaterial3D
var mat_cercha: StandardMaterial3D
var mat_poste: StandardMaterial3D
var mat_larguero: StandardMaterial3D
var mat_tabla: StandardMaterial3D
var mat_rojo: StandardMaterial3D
var mat_carton_a: StandardMaterial3D
var mat_carton_b: StandardMaterial3D
var mat_madera: StandardMaterial3D
var mat_madera_osc: StandardMaterial3D
var mat_metal: StandardMaterial3D
var mat_film: StandardMaterial3D
var mat_banda: StandardMaterial3D
var mat_lampara: StandardMaterial3D
var mat_claraboya: StandardMaterial3D
var mat_verde: StandardMaterial3D
var mat_blanco: StandardMaterial3D
var mat_naranja: StandardMaterial3D
var mat_negro: StandardMaterial3D
var mat_amarillo: StandardMaterial3D
var mat_marco: StandardMaterial3D
var mat_salida: StandardMaterial3D
var mats_tambor: Array[StandardMaterial3D] = []


func _ready() -> void:
	rng.seed = 9137
	_materiales()
	_hall()
	_racks()
	_luces()
	_senda()
	_lineas()
	_parches()
	_carteles()
	_utileria()
	_palets()
	_crear_aviso()
	# Esperamos un cuadro para que main.gd y el montacargas ya existan
	await get_tree().process_frame
	_limpiar_original()
	mc = get_parent().get_node("Montacargas")


func _process(_delta: float) -> void:
	if mc == null:
		return
	var conduciendo: bool = mc.get("conduciendo")
	if not conduciendo:
		aviso.visible = false
		return
	if carga:
		aviso.visible = true
		aviso.text = "[G] soltar palet"
	elif _palet_cercano() != null:
		aviso.visible = true
		aviso.text = "[G] agarrar palet"
	else:
		aviso.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if mc == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
		var conduciendo: bool = mc.get("conduciendo")
		if not conduciendo:
			return
		if carga:
			_soltar()
		else:
			var p := _palet_cercano()
			if p:
				_agarrar(p)


# ---------- Agarrar / soltar palets ----------

func _palet_cercano() -> PhysicsBody3D:
	var mejor: PhysicsBody3D = null
	var mejor_d := 99.0
	var alt: float = mc.get("altura")
	for p: PhysicsBody3D in get_tree().get_nodes_in_group("palets"):
		if p == carga:
			continue
		var l: Vector3 = mc.to_local(p.global_position)
		# Tiene que estar adelante, entre las horquillas y a la altura de las horquillas
		if absf(l.x) < 0.7 and l.z < -0.9 and l.z > -2.6 and absf(l.y - alt) < 0.3:
			var d := absf(l.x) + absf(l.z + 1.5)
			if d < mejor_d:
				mejor_d = d
				mejor = p
	return mejor


func _agarrar(p: PhysicsBody3D) -> void:
	carga = p
	mc.add_collision_exception_with(p)
	# Si el palet ya tiene física (lo empujaron), lo dejamos "agarrado" y sin simular
	if p is RigidBody3D:
		p.set_meta("agarrado", true)
		(p as RigidBody3D).freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		(p as RigidBody3D).freeze = true
	# Las cajas sueltas de arriba viajan trabadas en el palet (si no, quedarían en el aire)
	if p is RigidBody3D:
		for c in Fisica.trabar_carga(p as RigidBody3D):
			mc.add_collision_exception_with(c)
	var carro: Node3D = mc.get("carro")
	p.reparent(carro)
	p.position = Vector3(0.0, 0.07, -0.5)
	p.rotation = Vector3.ZERO
	# Hacemos más larga la colisión del montacargas, así el palet no atraviesa paredes
	var col: CollisionShape3D = mc.get_child(0)
	(col.shape as BoxShape3D).size = Vector3(1.3, 1.0, 3.65)
	col.position = Vector3(0.0, 0.5, -0.225)


func _soltar() -> void:
	var p := carga
	carga = null
	p.reparent(mc.get_parent())
	if not (p is RigidBody3D):
		mc.remove_collision_exception_with(p)
	# Lo bajamos hasta que se apoye en el piso o arriba de otro palet.
	# Hark (física): varios rayos, porque en los racks de la nave el palet se
	# apoya en los largueros (el medio está hueco).
	var y_apoyo := -INF
	for off in [Vector3.ZERO, Vector3(0.5, 0, 0.42), Vector3(-0.5, 0, 0.42), Vector3(0.5, 0, -0.42), Vector3(-0.5, 0, -0.42)]:
		var desde: Vector3 = p.to_global(off) + Vector3(0.0, 0.1, 0.0)
		var q := PhysicsRayQueryParameters3D.create(desde, desde + Vector3(0.0, -8.0, 0.0))
		q.exclude = [p.get_rid(), mc.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			y_apoyo = maxf(y_apoyo, hit.position.y)
	if y_apoyo > -INF:
		p.global_position.y = y_apoyo
	if p is RigidBody3D:
		p.remove_meta("agarrado")
		(p as RigidBody3D).freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		(p as RigidBody3D).freeze = false
		(p as RigidBody3D).sleeping = false
		# Con física, el palet queda pegado a la caja de choque del montacargas:
		# no chocan entre sí hasta que te alejás (si no, Jolt los separa de golpe)
		Fisica.excepcion_hasta_separar(mc, [p] + p.get_meta("carga_trabada", []))
		Fisica.soltar_carga(p as RigidBody3D)
	var col: CollisionShape3D = mc.get_child(0)
	(col.shape as BoxShape3D).size = Vector3(1.1, 1.0, 3.3)
	col.position = Vector3(0.0, 0.5, -0.05)
	if p is StaticBody3D and not p.has_meta("fisica"):
		Fisica.palet_apoyado(p as Node3D, mc)   # Hark: en altura se prueba con física


# ---------- Quitar lo viejo que molesta ----------

func _limpiar_original() -> void:
	for c in get_parent().get_children():
		# La pared derecha del pasillo original (ahora es un hueco hacia la ampliación)
		if c is CSGBox3D and absf(c.position.x - 3.6) < 0.05 and absf(c.size.z - LARGO) < 0.05:
			c.queue_free()
		# El pallet fijo viejo (estorbaba la senda peatonal)
		elif c is Node3D and not c is CSGShape3D and c.position.distance_to(Vector3(0.6, 0.0, -12.5)) < 0.01:
			c.queue_free()


# ---------- Materiales y helpers ----------

func _mat(color: Color, rugosidad := 0.9) -> StandardMaterial3D:
	var mt := StandardMaterial3D.new()
	mt.albedo_color = color
	mt.roughness = rugosidad
	return mt


func _mat_emisivo(color: Color, energia: float) -> StandardMaterial3D:
	var mt := _mat(color, 0.6)
	mt.emission_enabled = true
	mt.emission = color
	mt.emission_energy_multiplier = energia
	return mt


func _materiales() -> void:
	# Piso epoxi azul y parches de hormigón donde se descascaró
	mat_piso = _mat(Color(0.16, 0.28, 0.38), 0.35)
	mat_parche = _mat(Color(0.55, 0.55, 0.50), 0.95)
	mat_linea = _mat(Color(0.95, 0.75, 0.05), 0.6)
	# Paredes: chapa gris verdosa arriba, zócalo blanqueado abajo
	mat_pared = _mat(Color(0.45, 0.48, 0.46))
	mat_zocalo = _mat(Color(0.85, 0.85, 0.82))
	mat_costilla = _mat(Color(0.38, 0.41, 0.39))
	mat_techo = _mat(Color(0.30, 0.31, 0.32))
	mat_cercha = _mat(Color(0.10, 0.10, 0.11), 0.7)
	# Racks: parantes gris galvanizado, largueros naranja rojizo
	mat_poste = _mat(Color(0.68, 0.70, 0.72), 0.5)
	mat_larguero = _mat(Color(0.85, 0.25, 0.08), 0.5)
	mat_tabla = _mat(Color(0.55, 0.57, 0.58), 0.6)
	mat_rojo = _mat(Color(0.80, 0.12, 0.08), 0.6)
	mat_carton_a = _mat(Color(0.72, 0.55, 0.35))
	mat_carton_b = _mat(Color(0.60, 0.44, 0.28))
	mat_madera = _mat(Color(0.80, 0.62, 0.38))
	mat_madera_osc = _mat(Color(0.65, 0.48, 0.28))
	mat_metal = _mat(Color(0.65, 0.65, 0.67), 0.4)
	mat_film = _mat(Color(0.92, 0.94, 0.95, 0.38), 0.2)
	mat_film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_banda = _mat(Color(0.20, 0.30, 0.70), 0.6)
	mat_verde = _mat(Color(0.10, 0.45, 0.22), 0.8)
	mat_blanco = _mat(Color(0.85, 0.85, 0.82))
	mat_naranja = _mat(Color(0.90, 0.45, 0.10), 0.6)
	mat_negro = _mat(Color(0.05, 0.05, 0.06), 0.8)
	mat_amarillo = _mat(Color(0.95, 0.75, 0.05), 0.6)
	mat_marco = _mat(Color(0.25, 0.26, 0.28), 0.5)
	mat_lampara = _mat_emisivo(Color(0.95, 0.93, 0.78), 3.0)
	mat_claraboya = _mat_emisivo(Color(0.70, 0.85, 1.00), 1.2)
	mat_salida = _mat_emisivo(Color(0.15, 0.80, 0.30), 2.0)
	# Tambores de lubricantes
	mats_tambor = [
		_mat(Color(0.75, 0.12, 0.10), 0.5),
		_mat(Color(0.12, 0.25, 0.65), 0.5),
		_mat(Color(0.10, 0.50, 0.22), 0.5),
		_mat(Color(0.88, 0.88, 0.85), 0.5),
	]


func _csg(pos: Vector3, tam: Vector3, mat: Material) -> void:
	var b := CSGBox3D.new()
	b.size = tam
	b.position = pos
	b.material = mat
	b.use_collision = true
	add_child(b)


func _caja(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


# Caja visual con colisión (para cosas que no se pueden atravesar)
func _solido(pos: Vector3, tam: Vector3, mat: Material, tipo := "caja", masa := 30.0) -> void:
	var mi := _caja(self, pos, tam, mat)
	var cuerpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	cs.shape = bs
	cuerpo.add_child(cs)
	mi.add_child(cuerpo)
	if tipo != "":
		Destr.marcar(cuerpo, tipo, 2.5, masa)


func _cilindro(pos: Vector3, radio_sup: float, radio_inf: float, alto: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radio_sup
	cm.bottom_radius = radio_inf
	cm.height = alto
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func _cartel(texto: String, pos: Vector3, color: Color, tam := 64, giro := 0.0) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = tam
	l.pixel_size = 0.006
	l.modulate = color
	l.position = pos
	l.rotation_degrees.y = giro
	add_child(l)


# Cartel colgante con borde (como los del depósito real). Mira hacia +Z.
func _colgante(texto: String, pos: Vector3, ancho: float, fondo: Color, letra: Color, borde: Color) -> void:
	var raiz := Node3D.new()
	raiz.position = pos
	add_child(raiz)
	_caja(raiz, Vector3(0, 0, -0.012), Vector3(ancho + 0.08, 0.59, 0.02), _mat(borde, 0.6))
	_caja(raiz, Vector3(0, 0, 0.0), Vector3(ancho, 0.51, 0.03), _mat(fondo, 0.6))
	var alto_cable := ALTO - pos.y
	for sx in [-0.4, 0.4]:
		_caja(raiz, Vector3(sx * ancho, alto_cable / 2.0, 0.0), Vector3(0.012, alto_cable, 0.012), mat_negro)
	var l := Label3D.new()
	l.text = texto
	l.font_size = 44
	l.pixel_size = 0.004
	l.modulate = letra
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = (ancho - 0.1) / 0.004
	l.position = Vector3(0, 0, 0.02)
	raiz.add_child(l)


# ---------- El galpón nuevo ----------

func _hall() -> void:
	var cx := (X0 + X1) / 2.0
	var ancho := X1 - X0
	_csg(Vector3(cx, -0.1, -15.0), Vector3(ancho, 0.2, LARGO), mat_piso)                      # piso
	_csg(Vector3(cx, ALTO + 0.1, -15.0), Vector3(ancho, 0.2, LARGO), mat_techo)               # techo
	_csg(Vector3(cx, ALTO / 2.0, 0.1), Vector3(ancho + 0.2, ALTO, 0.2), mat_pared)            # pared de atrás
	_csg(Vector3(cx, ALTO / 2.0, -LARGO - 0.1), Vector3(ancho + 0.2, ALTO, 0.2), mat_pared)   # pared del fondo

	# Pared este, con un hueco de 2 m para la puerta de emergencia
	var mz := 1.0
	var za := 0.2
	var zb := PUERTA_Z + mz            # borde sur del hueco
	var zc := PUERTA_Z - mz            # borde norte del hueco
	var zd := -LARGO - 0.2
	_csg(Vector3(X1 + 0.1, ALTO / 2.0, (za + zb) / 2.0), Vector3(0.2, ALTO, za - zb), mat_pared)
	_csg(Vector3(X1 + 0.1, ALTO / 2.0, (zc + zd) / 2.0), Vector3(0.2, ALTO, zc - zd), mat_pared)
	_csg(Vector3(X1 + 0.1, (2.2 + ALTO) / 2.0, PUERTA_Z), Vector3(0.2, ALTO - 2.2, 2.0 * mz), mat_pared)
	# Zócalo blanqueado (1,8 m) en las paredes
	_caja(self, Vector3(X1 - 0.02, 0.9, (za + zb) / 2.0), Vector3(0.04, 1.8, za - zb), mat_zocalo)
	_caja(self, Vector3(X1 - 0.02, 0.9, (zc + zd) / 2.0), Vector3(0.04, 1.8, zc - zd), mat_zocalo)
	_caja(self, Vector3(cx, 0.9, -0.02), Vector3(ancho, 1.8, 0.04), mat_zocalo)
	_caja(self, Vector3(cx, 0.9, -LARGO + 0.02), Vector3(ancho, 1.8, 0.04), mat_zocalo)
	# Costillas de la chapa trapezoidal
	var z := -0.3
	while z > -LARGO + 0.2:
		if absf(z - PUERTA_Z) > 1.2:
			_caja(self, Vector3(X1 - 0.03, 2.9, z), Vector3(0.05, 2.2, 0.07), mat_costilla)
		z -= 0.6
	var x := X0 + 0.3
	while x < X1 - 0.2:
		_caja(self, Vector3(x, 2.9, -0.03), Vector3(0.07, 2.2, 0.05), mat_costilla)
		_caja(self, Vector3(x, 2.9, -LARGO + 0.03), Vector3(0.07, 2.2, 0.05), mat_costilla)
		x += 0.6

	# Puerta de emergencia: doble, de aluminio, vidrio esmerilado y barra antipánico
	_csg(Vector3(X1 + 0.1, 1.1, PUERTA_Z), Vector3(0.2, 2.2, 2.0 * mz), mat_marco)
	for dz in [-0.48, 0.48]:
		_caja(self, Vector3(X1 - 0.03, 1.07, PUERTA_Z + dz), Vector3(0.05, 2.1, 0.9), mat_metal)
		_caja(self, Vector3(X1 - 0.06, 1.45, PUERTA_Z + dz), Vector3(0.02, 1.0, 0.6), _mat_emisivo(Color(0.72, 0.86, 0.90), 0.3))
		_caja(self, Vector3(X1 - 0.08, 1.0, PUERTA_Z + dz), Vector3(0.04, 0.08, 0.75), mat_rojo)
	# Cartel verde de salida arriba de la puerta
	_caja(self, Vector3(X1 - 0.04, 2.5, PUERTA_Z), Vector3(0.04, 0.32, 1.5), mat_salida)
	_cartel("SALIDA DE EMERGENCIA", Vector3(X1 - 0.07, 2.5, PUERTA_Z), Color(0.02, 0.15, 0.05), 36, -90.0)
	# Franjas amarillas y negras en el umbral
	for j in 8:
		var m := mat_amarillo if j % 2 == 0 else mat_negro
		_caja(self, Vector3(X1 - 0.35, 0.012, PUERTA_Z - 1.0 + 0.125 + 0.25 * j), Vector3(0.6, 0.014, 0.25), m)
	# Extintor al lado de la puerta
	_cilindro(Vector3(X1 - 0.14, 0.95, -12.25), 0.08, 0.08, 0.45, mat_rojo)
	_caja(self, Vector3(X1 - 0.14, 1.22, -12.25), Vector3(0.08, 0.1, 0.08), mat_negro)
	_caja(self, Vector3(X1 - 0.03, 1.6, -12.25), Vector3(0.03, 0.3, 0.3), mat_rojo)
	_cartel("EXTINTOR", Vector3(X1 - 0.06, 1.6, -12.25), Color(0.95, 0.95, 0.95), 28, -90.0)

	# Cerchas negras bajo la chapa del techo y correas
	for zz in [-3.0, -9.0, -15.0, -21.0, -27.0]:
		_caja(self, Vector3(cx, ALTO - 0.28, zz), Vector3(ancho, 0.14, 0.16), mat_cercha)
		for xx in [X0 + 1.5, cx, X1 - 1.5]:
			_caja(self, Vector3(xx, ALTO - 0.14, zz), Vector3(0.1, 0.14, 0.12), mat_cercha)
	for xx in [9.0, 15.0]:
		_caja(self, Vector3(xx, ALTO - 0.1, -15.0), Vector3(0.1, 0.1, LARGO), mat_cercha)
	# Claraboyas translúcidas
	for xx in [9.0, 15.0]:
		for zz in [-6.0, -16.0, -26.0]:
			_caja(self, Vector3(xx, ALTO - 0.02, zz), Vector3(1.0, 0.03, 3.0), mat_claraboya)


func _racks() -> void:
	var z := -3.0
	var i := 0
	var k := 0
	while z > -LARGO + 2.0:
		if i != 4:   # hueco para la senda peatonal
			_estante(Vector3(9.0, 0.0, z), char(65 + k))
			_estante(Vector3(15.0, 0.0, z), char(65 + k))
			k += 1
		z -= 2.6
		i += 1


func _placa(padre: Node3D, texto: String, pos: Vector3, giro: float) -> void:
	var raiz := Node3D.new()
	raiz.position = pos
	raiz.rotation_degrees.y = giro
	padre.add_child(raiz)
	_caja(raiz, Vector3.ZERO, Vector3(0.42, 0.3, 0.03), mat_banda)
	var l := Label3D.new()
	l.text = texto
	l.font_size = 64
	l.pixel_size = 0.005
	l.modulate = Color(0.95, 0.95, 0.95)
	l.position = Vector3(0, 0, 0.02)
	raiz.add_child(l)


func _estante(centro: Vector3, letra := "") -> void:
	var raiz := Node3D.new()
	raiz.position = centro
	add_child(raiz)

	var cuerpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 3.2, 2.4)
	cs.shape = bs
	cs.position.y = 1.6
	cuerpo.add_child(cs)
	raiz.add_child(cuerpo)
	Destr.marcar(cuerpo, "rack", 3.5, 300.0)
	raiz.set_meta("rack_raiz", true)
	# Letra del módulo, del lado del pasillo (cuelga del rack, así se cae con él)
	if letra != "":
		_placa(raiz, letra, Vector3(-0.54, 3.0, 0.0), -90.0)

	# Parantes gris galvanizado con protector rojo en la base
	for sx in [-0.46, 0.46]:
		for sz in [-1.16, 1.16]:
			_caja(raiz, Vector3(sx, 1.6, sz), Vector3(0.08, 3.2, 0.08), mat_poste)
			_caja(raiz, Vector3(sx, 0.2, sz), Vector3(0.14, 0.4, 0.14), mat_rojo)

	for y in [0.3, 1.3, 2.3]:
		# Largueros naranjas y bandeja de chapa
		for sx in [-0.46, 0.46]:
			_caja(raiz, Vector3(sx, y - 0.04, 0), Vector3(0.05, 0.12, 2.4), mat_larguero)
		_caja(raiz, Vector3(0, y, 0), Vector3(0.96, 0.04, 2.4), mat_tabla)
		var zc := -1.0
		while zc < 0.9:
			var ancho := rng.randf_range(0.45, 0.8)
			var alto := rng.randf_range(0.3, 0.7)
			var fondo := rng.randf_range(0.5, 0.85)
			if zc + ancho > 1.15:
				ancho = 1.15 - zc
			if ancho < 0.2:
				break
			if rng.randf() < 0.8:
				var r := rng.randf()
				var mat: StandardMaterial3D = mat_carton_a
				if r < 0.2:
					mat = mat_madera      # cajón de madera
				elif r < 0.6:
					mat = mat_carton_b
				var caja := _caja(raiz, Vector3(0, y + 0.03 + alto / 2.0, zc + ancho / 2.0), Vector3(fondo, alto, ancho), mat)
				caja.set_meta("carga", true)
			zc += ancho + 0.1


func _luces() -> void:
	# Sin sombras para no hacer lento el juego (podés probar con true)
	for x in [6.0, 12.0]:
		var z := -2.0
		while z > -LARGO:
			_caja(self, Vector3(x, ALTO - 0.05, z), Vector3(0.3, 0.08, 1.4), mat_lampara)
			var luz := OmniLight3D.new()
			luz.position = Vector3(x, ALTO - 0.6, z)
			luz.omni_range = 8.0
			luz.light_energy = 1.4
			luz.light_color = Color(1.0, 0.95, 0.8)
			luz.shadow_enabled = false
			add_child(luz)
			z -= 6.0


# ---------- Piso: senda peatonal, líneas amarillas y parches ----------

# Senda peatonal (cruza los 3 pasillos, en z = -13.4)
func _senda() -> void:
	_caja(self, Vector3(6.1, 0.006, PUERTA_Z), Vector3(19.0, 0.012, 2.0), mat_verde)
	for dz in [-0.95, 0.95]:
		_caja(self, Vector3(6.1, 0.011, PUERTA_Z + dz), Vector3(19.0, 0.02, 0.1), mat_blanco)
	var x := -2.9
	while x < 15.4:
		_caja(self, Vector3(x, 0.011, PUERTA_Z), Vector3(0.45, 0.02, 1.7), mat_blanco)
		x += 0.9


# Líneas amarillas al pie de los racks y eje central discontinuo
func _lineas() -> void:
	var tramos := [[-0.4, -12.3], [-14.5, -29.7]]
	for x in [3.62, 8.35, 9.65, 14.35]:
		for t in tramos:
			var a: float = t[0]
			var b: float = t[1]
			_caja(self, Vector3(x, 0.011, (a + b) / 2.0), Vector3(0.1, 0.02, a - b), mat_linea)
	for x in [6.0, 12.0]:
		var z := -1.0
		while z > -29.5:
			if absf(z - PUERTA_Z) > 1.3:
				_caja(self, Vector3(x, 0.011, z), Vector3(0.1, 0.02, 0.3), mat_linea)
			z -= 0.8


# Manchas donde se descascaró el epoxi
func _parches() -> void:
	for _i in 45:
		var px := rng.randf_range(X0 + 0.5, X1 - 0.5)
		var pz := rng.randf_range(-1.0, -LARGO + 1.0)
		var tam := Vector3(rng.randf_range(0.3, 1.4), 0.008, rng.randf_range(0.2, 1.0))
		_caja(self, Vector3(px, 0.004, pz), tam, mat_parche)


# ---------- Carteles colgantes ----------

func _carteles() -> void:
	var rojo := Color(0.80, 0.10, 0.08)
	var blanco := Color(0.95, 0.95, 0.93)
	var xs := [0.0, 6.0, 12.0]
	for i in 3:
		_colgante("PASILLO %d" % (i + 1), Vector3(xs[i], 3.3, -3.2), 1.6, Color(0.94, 0.72, 0.29), Color(0.10, 0.08, 0.04), Color(0.30, 0.22, 0.05))
		_colgante("SENDA PEATONAL", Vector3(xs[i], 3.3, PUERTA_Z), 2.0, Color(0.10, 0.45, 0.22), blanco, Color(0.05, 0.25, 0.12))
	_colgante("EXPEDICION", Vector3(6.0, 3.3, -8.0), 1.8, blanco, rojo, rojo)
	_colgante("AREA DE MAIN COMPONENTS", Vector3(12.0, 3.3, -20.0), 3.0, blanco, rojo, rojo)
	_colgante("AREA PARA LUBRICANTES", Vector3(4.5, 3.3, -26.0), 2.8, blanco, rojo, rojo)
	_colgante("ARMARIOS PARA INFLAMABLES Y CORROSIVOS", Vector3(12.0, 3.3, -28.0), 3.4, blanco, rojo, rojo)


# ---------- Utilería: zorras, conos, tambores, armarios ----------

func _utileria() -> void:
	# Zorras manuales naranjas
	_zorra(Vector3(3.95, 0.0, -4.0), 0.0)
	_zorra(Vector3(14.0, 0.0, -8.0), 180.0)
	_zorra(Vector3(8.05, 0.0, -17.5), 0.0)
	# Conos
	_cono(Vector3(3.95, 0.0, -12.0))
	_cono(Vector3(8.1, 0.0, -12.0))
	_cono(Vector3(9.9, 0.0, -14.9))
	_cono(Vector3(14.2, 0.0, -14.9))
	# Hark (física): tacho, cajón y road-case son props (fisica/perfiles): quietos
	# no cuestan nada; si los tocás se despiertan y se mueven según su masa.
	# Tacho naranja con bolsa negra (12 kg)
	Fisica.crear_prop(self, Vector3(8.1, 0.0, -1.3), 0.0, "tacho", [
		{"pos": Vector3(0, 0.45, 0), "tam": Vector3(0.5, 0.9, 0.5), "mat": mat_naranja},
		{"pos": Vector3(0, 0.93, 0), "tam": Vector3(0.53, 0.1, 0.53), "mat": mat_negro}])
	# Cajón de herramientas rojo (80 kg) y road-case negro con esquineros (40 kg)
	Fisica.crear_prop(self, Vector3(14.0, 0.0, -1.2), 0.0, "cajon",
		[{"pos": Vector3(0, 0.45, 0), "tam": Vector3(1.0, 0.9, 0.55), "mat": mat_rojo}])
	Fisica.crear_prop(self, Vector3(9.95, 0.0, -1.2), 0.0, "caja_pesada", [
		{"pos": Vector3(0, 0.35, 0), "tam": Vector3(1.0, 0.7, 0.6), "mat": mat_negro},
		{"pos": Vector3(-0.5, 0.35, 0), "tam": Vector3(0.05, 0.72, 0.62), "mat": mat_metal, "col": false},
		{"pos": Vector3(0.5, 0.35, 0), "tam": Vector3(0.05, 0.72, 0.62), "mat": mat_metal, "col": false}])

	# Zona de lubricantes: tambores de colores sobre una batea amarilla
	_batea(Vector3(4.5, 0.0, -28.7), "BC-8")

	# Armarios de seguridad: rojo = inflamables, celeste = corrosivos
	_armario(Vector3(11.3, 1.0, -29.7), mat_rojo, "INF-01")
	_armario(Vector3(12.7, 1.0, -29.7), _mat(Color(0.45, 0.70, 0.85), 0.5), "COR-01")


# Zorra manual (prop de 70 kg, Hark): antes no tenía colisión.
func _zorra(pos: Vector3, giro: float) -> void:
	Fisica.crear_prop(self, pos, giro, "zorra", [
		{"pos": Vector3(-0.28, 0.05, -0.1), "tam": Vector3(0.16, 0.08, 1.1), "mat": mat_naranja},
		{"pos": Vector3(0.28, 0.05, -0.1), "tam": Vector3(0.16, 0.08, 1.1), "mat": mat_naranja},
		{"pos": Vector3(0, 0.14, 0.48), "tam": Vector3(0.75, 0.16, 0.18), "mat": mat_negro},
		{"pos": Vector3(0, 0.55, 0.62), "tam": Vector3(0.04, 0.9, 0.04), "mat": mat_negro, "rot": Vector3(25, 0, 0), "col": false}])


# Cono (prop de 1,5 kg, Hark): antes no tenía colisión.
func _cono(pos: Vector3) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.13
	cm.height = 0.6
	Fisica.crear_prop(self, pos, 0.0, "cono", [
		{"pos": Vector3(0, 0.015, 0), "tam": Vector3(0.32, 0.03, 0.32), "mat": mat_negro, "col": false},
		{"pos": Vector3(0, 0.33, 0), "malla": cm, "mat": mat_naranja, "col": false},
		{"pos": Vector3(0, 0.3, 0), "tam": Vector3(0.3, 0.6, 0.3), "oculta": true}])


# Tambor de 200 L (prop de 180 kg, Hark)
func _tambor(pos: Vector3, mat: Material) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.28
	cm.height = 0.88
	var sh := CylinderShape3D.new()
	sh.radius = 0.28
	sh.height = 0.88
	Fisica.crear_prop(self, pos, 0.0, "tambor", [{"pos": Vector3(0, 0.44, 0), "malla": cm, "mat": mat, "forma": sh}])


func _batea(pos: Vector3, codigo: String) -> void:
	_caja(self, pos + Vector3(0, 0.03, 0), Vector3(1.8, 0.06, 1.9), mat_amarillo)
	for sx in [-0.9, 0.9]:
		_solido(pos + Vector3(sx, 0.12, 0), Vector3(0.06, 0.24, 1.9), mat_amarillo, "")
	for sz in [-0.95, 0.95]:
		_solido(pos + Vector3(0, 0.12, sz), Vector3(1.8, 0.24, 0.06), mat_amarillo, "")
	var k := 0
	for ix in 2:
		for iz in 2:
			_tambor(pos + Vector3(-0.4 + 0.8 * ix, 0.06, -0.4 + 0.8 * iz), mats_tambor[k])
			k += 1
	_cartel(codigo, pos + Vector3(0, 0.12, 0.99), Color(0.10, 0.08, 0.04), 28)


func _armario(pos: Vector3, mat: Material, etiqueta: String) -> void:
	# prop de 120 kg (Hark): a mano no se mueve, el montacargas sí
	Fisica.crear_prop(self, pos - Vector3(0, 1.0, 0), 0.0, "armario",
		[{"pos": Vector3(0, 1.0, 0), "tam": Vector3(1.0, 2.0, 0.5), "mat": mat}])
	_cartel(etiqueta, pos + Vector3(0, 0.6, 0.27), Color(0.95, 0.95, 0.95), 32)


# ---------- Palets con mercadería ----------

# pos = centro de la base del palet. "capas" = cuántas filas de cajas lleva (cada una mide 0.3).
# tipo: 0 = cajas de cartón, 1 = cajón de madera con marco metálico, 2 = envuelto en film.
func _palet(pos: Vector3, giro: float, capas: int, tipo := 0) -> void:
	var p := StaticBody3D.new()
	p.position = pos
	p.rotation_degrees.y = giro
	p.add_to_group("palets")
	add_child(p)
	# Masa real aprox.: madera 22 kg + carga (cartón 48 kg por capa, collar 110, film 90)
	var kg_capa: float = [48.0, 110.0, 90.0][tipo]
	Destr.marcar(p, "palet", 3.2, 22.0 + kg_capa * capas)
	# Física de logística (fisica/Fisica.gd): cuando el montacargas lo empuja,
	# Destruccion lo pasa a RigidBody y Fisica.convertir_palet le da su perfil.
	p.set_meta("fisica", {"capas": capas, "tipo": tipo})

	# Base de madera clara
	_caja(p, Vector3(0, 0.13, 0), Vector3(1.2, 0.04, 1.0), mat_madera)
	for sx in [-0.5, 0.0, 0.5]:
		_caja(p, Vector3(sx, 0.055, 0), Vector3(0.1, 0.11, 1.0), mat_madera_osc)

	var y := 0.15 + 0.3 * capas   # alto total
	var z_et := 0.485
	match tipo:
		1:
			_collar(p, capas)
			z_et = 0.52
		2:
			_film(p, capas)
			z_et = 0.5
		_:
			# Cajas apiladas (4 por capa)
			var yy := 0.15
			for _i in capas:
				for sx in [-0.3, 0.3]:
					for sz in [-0.24, 0.24]:
						var mat := mat_carton_a if rng.randf() < 0.5 else mat_carton_b
						var cj := _caja(p, Vector3(sx, yy + 0.15, sz), Vector3(0.56, 0.29, 0.46), mat)
						cj.set_meta("caja_estiba", true)   # al pasar a física, cada caja cae por su cuenta
				yy += 0.3

	# Colisión de todo el palet
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.2, y, 1.0)
	cs.shape = bs
	cs.position.y = y / 2.0
	p.add_child(cs)

	# Etiqueta con el número de palet
	n_palet += 1
	var l := Label3D.new()
	l.text = "P-%04d" % (1000 + n_palet)
	l.font_size = 32
	l.pixel_size = 0.003
	l.modulate = Color(0.10, 0.07, 0.04)
	l.position = Vector3(0, 0.3, z_et)
	p.add_child(l)


# Cajón de madera con marco metálico (se apilan los collares)
func _collar(p: Node3D, capas: int) -> void:
	var h := 0.3 * capas
	_caja(p, Vector3(0, 0.15 + h / 2.0, 0), Vector3(1.1, h - 0.02, 0.9), mat_carton_b)   # relleno
	for i in capas:
		var yc := 0.3 + 0.3 * i
		_caja(p, Vector3(0, yc, 0.485), Vector3(1.2, 0.27, 0.03), mat_madera)
		_caja(p, Vector3(0, yc, -0.485), Vector3(1.2, 0.27, 0.03), mat_madera)
		_caja(p, Vector3(0.585, yc, 0), Vector3(0.03, 0.27, 0.94), mat_madera)
		_caja(p, Vector3(-0.585, yc, 0), Vector3(0.03, 0.27, 0.94), mat_madera)
	for sx in [-0.6, 0.6]:
		for sz in [-0.5, 0.5]:
			_caja(p, Vector3(sx, 0.15 + h / 2.0, sz), Vector3(0.05, h, 0.05), mat_metal)
	_caja(p, Vector3(0, 0.15 + h - 0.01, 0), Vector3(1.2, 0.02, 1.0), mat_madera_osc)    # tapa


# Mercadería envuelta en film transparente con flejes azules
func _film(p: Node3D, capas: int) -> void:
	var h := 0.3 * capas
	_caja(p, Vector3(0, 0.15 + h / 2.0, 0), Vector3(1.1, h - 0.02, 0.9), mat_carton_a)
	_caja(p, Vector3(0, 0.15 + h / 2.0, 0), Vector3(1.18, h, 0.98), mat_film)
	for f in [0.33, 0.66]:
		_caja(p, Vector3(0, 0.15 + h * f, 0), Vector3(1.19, 0.05, 0.99), mat_banda)


func _palets() -> void:
	# Pasillo 1 (el original)
	_palet(Vector3(1.6, 0.0, -6.0), 0.0, 2, 2)
	_palet(Vector3(1.6, 0.0, -9.0), 180.0, 3, 1)
	_palet(Vector3(1.6, 0.0, -18.0), 0.0, 2, 0)
	_palet(Vector3(1.6, 0.0, -22.0), 0.0, 2, 1)
	_palet(Vector3(1.6, 0.75, -22.0), 0.0, 2, 1)    # apilado arriba del anterior
	_palet(Vector3(1.6, 0.0, -26.0), 180.0, 2, 2)
	# Pasillo 2
	_palet(Vector3(4.3, 0.0, -5.0), 0.0, 3, 0)
	_palet(Vector3(4.3, 0.0, -8.0), 180.0, 2, 2)
	_palet(Vector3(4.3, 0.0, -17.0), 0.0, 2, 1)
	_palet(Vector3(4.3, 0.0, -20.0), 0.0, 3, 2)
	_palet(Vector3(7.7, 0.0, -23.0), 180.0, 2, 0)
	_palet(Vector3(7.7, 0.0, -26.0), 0.0, 2, 1)
	_palet(Vector3(7.7, 0.75, -26.0), 0.0, 2, 1)    # apilado
	# Pasillo 3
	_palet(Vector3(10.3, 0.0, -6.0), 0.0, 2, 2)
	_palet(Vector3(10.3, 0.0, -9.0), 180.0, 3, 1)
	_palet(Vector3(10.3, 0.0, -18.0), 0.0, 2, 0)
	_palet(Vector3(10.3, 0.0, -21.0), 180.0, 2, 2)
	_palet(Vector3(13.7, 0.0, -24.0), 0.0, 3, 1)
	_palet(Vector3(13.7, 0.0, -27.0), 180.0, 2, 0)


func _crear_aviso() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 2
	add_child(capa)
	aviso = Label.new()
	aviso.add_theme_font_size_override("font_size", 22)
	aviso.add_theme_color_override("font_color", Color(0.94, 0.72, 0.29))
	aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	aviso.offset_left = -330
	aviso.offset_right = 330
	aviso.offset_top = -210
	aviso.offset_bottom = -170
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso.visible = false
	capa.add_child(aviso)