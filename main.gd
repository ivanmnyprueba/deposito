extends Node3D
# Arma todo por código: pasillo del depósito + oficina con baño y sala de
# reuniones, jugador y HUD. Así no hay que crear nodos a mano.

const LARGO := 30.0
const ANCHO := 7.0
const ALTO := 4.0
const ALTO_OF := 3.0        # altura del techo en la oficina
const PUERTA_ALTO := 2.2
const Destr := preload("res://Destruccion.gd")   # física y destrucción
const SOMBRAS := true   # ponelo en false si tu PC va lenta

var rng := RandomNumberGenerator.new()

var mat_piso: StandardMaterial3D
var mat_pared: StandardMaterial3D
var mat_techo: StandardMaterial3D
var mat_poste: StandardMaterial3D
var mat_tabla: StandardMaterial3D
var mat_carton_a: StandardMaterial3D
var mat_carton_b: StandardMaterial3D
var mat_linea: StandardMaterial3D
var mat_lampara: StandardMaterial3D
var mat_negro: StandardMaterial3D
var mat_salida: StandardMaterial3D
# Oficina
var mat_pared_of: StandardMaterial3D
var mat_piso_of: StandardMaterial3D
var mat_piso_reu: StandardMaterial3D
var mat_piso_bano: StandardMaterial3D
var mat_techo_of: StandardMaterial3D
var mat_azulejo: StandardMaterial3D
var mat_mueble: StandardMaterial3D
var mat_metal: StandardMaterial3D
var mat_silla: StandardMaterial3D
var mat_blanco: StandardMaterial3D
var mat_pizarra: StandardMaterial3D
var mat_puerta: StandardMaterial3D
var mat_pantalla: StandardMaterial3D
var mat_espejo: StandardMaterial3D
var mat_vidrio: StandardMaterial3D
var mat_fachada: StandardMaterial3D

var jugador: CharacterBody3D
var figura: Node3D
var luz_parpadeo: OmniLight3D
var luz_bano: OmniLight3D
var etiqueta_reloj: Label
var etiqueta_aviso: Label
var puertas: Array[Node3D] = []
var tiempo := 0.0


func _ready() -> void:
	rng.seed = 4721
	_crear_materiales()
	_crear_ambiente()
	_crear_pasillo()
	_crear_estantes()
	_crear_pallet()
	_crear_luces()
	_crear_figura()
	_crear_oficina()
	_crear_cajas_sueltas()
	_crear_exterior()
	_crear_empleados()
	_crear_destruccion()
	_crear_jugador()
	_crear_hud()


func _process(delta: float) -> void:
	tiempo += delta

	# Una luz del pasillo que parpadea de vez en cuando
	if luz_parpadeo:
		var f := 1.0
		if fmod(tiempo, 7.0) > 6.5:
			f = rng.randf_range(0.0, 0.6)
		luz_parpadeo.light_energy = 1.6 * f

	# La luz del baño también parpadea, pero en otro momento
	if luz_bano:
		var fb := 1.0
		if fmod(tiempo + 2.0, 5.0) > 4.3:
			fb = rng.randf_range(0.0, 0.8)
		luz_bano.light_energy = 1.0 * fb

	# La figura del fondo desaparece si te acercás
	if figura and jugador:
		figura.visible = jugador.global_position.distance_to(figura.global_position) > 11.0

	# HUD: reloj del turno
	if etiqueta_reloj:
		var total := 3 * 3600 + 12 * 60 + int(tiempo)
		etiqueta_reloj.text = "TURNO NOCHE  %02d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]

	# HUD: aviso para abrir/cerrar puertas
	if etiqueta_aviso:
		var p := _puerta_cercana()
		if p == null:
			etiqueta_aviso.visible = false
		else:
			var abierta: bool = p.get_meta("abierta")
			etiqueta_aviso.visible = true
			etiqueta_aviso.text = "[E] cerrar puerta" if abierta else "[E] abrir puerta"


func _unhandled_input(event: InputEvent) -> void:
	# E = abrir / cerrar la puerta que tengas cerca
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		var p := _puerta_cercana()
		if p:
			_alternar_puerta(p)


# ---------- Materiales ----------

func _mat(color: Color, rugosidad := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	return m


func _mat_emisivo(color: Color, energia := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energia
	return m


func _crear_materiales() -> void:
	mat_fachada = _mat(Color(0.45, 0.50, 0.60), 0.8)
	mat_piso = _mat(Color(0.30, 0.30, 0.31))
	mat_pared = _mat(Color(0.42, 0.44, 0.46))
	mat_techo = _mat(Color(0.20, 0.21, 0.23))
	mat_poste = _mat(Color(0.85, 0.50, 0.15), 0.6)
	mat_tabla = _mat(Color(0.18, 0.36, 0.65), 0.6)
	mat_carton_a = _mat(Color(0.72, 0.54, 0.35))
	mat_carton_b = _mat(Color(0.60, 0.44, 0.28))
	mat_linea = _mat(Color(0.85, 0.72, 0.17))
	mat_lampara = _mat_emisivo(Color(0.95, 0.93, 0.78), 3.0)
	mat_negro = _mat(Color(0.02, 0.02, 0.03))
	mat_salida = _mat_emisivo(Color(0.2, 0.9, 0.3), 2.5)

	mat_pared_of = _mat(Color(0.62, 0.60, 0.55))
	mat_piso_of = _mat(Color(0.20, 0.23, 0.28))
	mat_piso_reu = _mat(Color(0.25, 0.20, 0.18))
	mat_piso_bano = _mat(Color(0.50, 0.55, 0.56), 0.4)
	mat_techo_of = _mat(Color(0.45, 0.45, 0.45))
	mat_azulejo = _mat(Color(0.62, 0.72, 0.74), 0.4)
	mat_mueble = _mat(Color(0.33, 0.22, 0.14), 0.7)
	mat_metal = _mat(Color(0.42, 0.45, 0.48), 0.5)
	mat_silla = _mat(Color(0.10, 0.11, 0.14))
	mat_blanco = _mat(Color(0.85, 0.85, 0.82), 0.4)
	mat_pizarra = _mat(Color(0.88, 0.88, 0.85), 0.5)
	mat_puerta = _mat(Color(0.38, 0.27, 0.17), 0.7)
	mat_pantalla = _mat_emisivo(Color(0.25, 0.75, 0.65), 1.2)
	mat_espejo = _mat_emisivo(Color(0.35, 0.42, 0.45), 0.4)
	mat_vidrio = _mat(Color(0.45, 0.62, 0.70, 0.25), 0.1)
	mat_vidrio.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


# ---------- Ambiente ----------

func _crear_ambiente() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.34, 0.36)
	env.ambient_light_energy = 0.35
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.09, 0.10)
	env.fog_density = 0.035
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ---------- Geometría ----------

# Caja con colisión hecha con CSG (piso, paredes, techo)
func _csg(pos: Vector3, tam: Vector3, mat: Material) -> void:
	var b := CSGBox3D.new()
	b.size = tam
	b.position = pos
	b.material = mat
	b.use_collision = true
	add_child(b)


# Caja solo visual, hija de otro nodo
func _visual(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


# Caja visual con colisión
func _solido(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material, tipo := "mueble") -> void:
	var mi := _visual(padre, pos, tam, mat)
	var cuerpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	cs.shape = bs
	cuerpo.add_child(cs)
	mi.add_child(cuerpo)
	match tipo:
		"pared": Destr.marcar(cuerpo, "pared", 4.0, 70.0)
		"puerta": Destr.marcar(cuerpo, "puerta", 2.5, 40.0)
		"vidrio":
			Destr.marcar(cuerpo, "vidrio", 1.5, 10.0)
			mi.set_meta("vidrio", true)
		"caja": Destr.marcar(cuerpo, "caja", 2.5, 40.0)
		"mueble": Destr.marcar(cuerpo, "mueble", 2.5, 40.0)


# Pared rompible: se arma con paneles de ~1.5 m (cada uno se rompe por separado)
func _muro(pos: Vector3, tam: Vector3, mat: Material) -> void:
	var a_lo_x := tam.x >= tam.z
	var largo := tam.x if a_lo_x else tam.z
	var nh := maxi(1, int(ceil(largo / 1.5 - 0.01)))
	var nv := maxi(1, int(ceil(tam.y / 1.5 - 0.01)))
	var paso_h := largo / nh
	var paso_v := tam.y / nv
	for i in nh:
		for j in nv:
			var off := -largo / 2.0 + paso_h * (i + 0.5)
			var cy := pos.y - tam.y / 2.0 + paso_v * (j + 0.5)
			var p: Vector3
			var t: Vector3
			if a_lo_x:
				p = Vector3(pos.x + off, cy, pos.z)
				t = Vector3(paso_h, paso_v, tam.z)
			else:
				p = Vector3(pos.x, cy, pos.z + off)
				t = Vector3(tam.x, paso_v, paso_h)
			_solido(self, p, t, mat, "pared")


func quitar_puerta(p: Node3D) -> void:
	puertas.erase(p)


func _crear_empleados() -> void:
	var e := Node3D.new()
	e.name = "Empleados"
	e.set_script(load("res://Empleados.gd"))
	add_child(e)


func _crear_destruccion() -> void:
	var d := Node3D.new()
	d.name = "Destruccion"
	d.set_script(Destr)
	add_child(d)


func _crear_pasillo() -> void:
	var cz := -LARGO / 2.0
	_csg(Vector3(0, -0.1, cz), Vector3(ANCHO, 0.2, LARGO), mat_piso)                 # piso
	_csg(Vector3(0, ALTO + 0.1, cz), Vector3(ANCHO, 0.2, LARGO), mat_techo)          # techo
	_csg(Vector3(ANCHO / 2.0 + 0.1, ALTO / 2.0, cz), Vector3(0.2, ALTO, LARGO), mat_pared)   # pared der
	_csg(Vector3(0, ALTO / 2.0, -LARGO - 0.1), Vector3(ANCHO, ALTO, 0.2), mat_pared)  # pared del fondo
	_csg(Vector3(0, ALTO / 2.0, 0.1), Vector3(ANCHO, ALTO, 0.2), mat_pared)           # pared de atrás

	# Pared izquierda, con un hueco para la puerta de la oficina (en z = -13.4)
	var xi := -ANCHO / 2.0 - 0.1
	_csg(Vector3(xi, ALTO / 2.0, -6.4), Vector3(0.2, ALTO, 12.8), mat_pared)
	_csg(Vector3(xi, ALTO / 2.0, -22.0), Vector3(0.2, ALTO, 16.0), mat_pared)
	_csg(Vector3(xi, (PUERTA_ALTO + ALTO) / 2.0, -13.4), Vector3(0.2, ALTO - PUERTA_ALTO, 1.2), mat_pared)

	# Líneas amarillas pintadas en el piso
	for x in [-1.3, 1.3]:
		_visual(self, Vector3(x, 0.01, cz), Vector3(0.12, 0.02, LARGO - 0.4), mat_linea)

	# Cartel verde de salida en el fondo
	_visual(self, Vector3(0, 3.2, -LARGO + 0.05), Vector3(1.2, 0.35, 0.05), mat_salida)


func _crear_estantes() -> void:
	var x_estante := ANCHO / 2.0 - 0.55
	var z := -3.0
	var indice := 0
	while z > -LARGO + 2.0:
		if indice != 4:   # hueco: acá está la puerta de la oficina (lado izquierdo)
			_estante(Vector3(-x_estante, 0, z))
			_estante(Vector3(x_estante, 0, z))
		z -= 2.6
		indice += 1


func _estante(centro: Vector3) -> void:
	var raiz := Node3D.new()
	raiz.position = centro
	add_child(raiz)

	# Colisión del estante completo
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

	# Postes
	for sx in [-0.46, 0.46]:
		for sz in [-1.16, 1.16]:
			_visual(raiz, Vector3(sx, 1.6, sz), Vector3(0.08, 3.2, 0.08), mat_poste)

	# Tres niveles con cajas
	for y in [0.3, 1.3, 2.3]:
		_visual(raiz, Vector3(0, y, 0), Vector3(1.0, 0.06, 2.4), mat_tabla)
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
				var mat := mat_carton_a if rng.randf() < 0.5 else mat_carton_b
				var caja := _visual(raiz, Vector3(0, y + 0.03 + alto / 2.0, zc + ancho / 2.0), Vector3(fondo, alto, ancho), mat)
				caja.set_meta("carga", true)
			zc += ancho + 0.1


func _crear_pallet() -> void:
	var raiz := Node3D.new()
	raiz.position = Vector3(0.6, 0, -12.5)
	add_child(raiz)
	_solido(raiz, Vector3(0, 0.08, 0), Vector3(1.2, 0.16, 0.9), mat_tabla, "caja")
	_solido(raiz, Vector3(-0.28, 0.5, 0), Vector3(0.55, 0.55, 0.8), mat_carton_a, "caja")
	_solido(raiz, Vector3(0.3, 0.45, 0.05), Vector3(0.5, 0.45, 0.7), mat_carton_b, "caja")
	_solido(raiz, Vector3(-0.1, 1.0, 0), Vector3(0.6, 0.45, 0.7), mat_carton_b, "caja")


# ---------- Luces del pasillo ----------

func _crear_luces() -> void:
	var z := -2.0
	var n := 0
	while z > -LARGO:
		_visual(self, Vector3(0, ALTO - 0.05, z), Vector3(0.3, 0.08, 1.4), mat_lampara)
		var luz := OmniLight3D.new()
		luz.position = Vector3(0, ALTO - 0.6, z)
		luz.omni_range = 9.0
		luz.light_energy = 1.6
		luz.light_color = Color(1.0, 0.95, 0.8)
		luz.shadow_enabled = SOMBRAS
		add_child(luz)
		if n == 2:
			luz_parpadeo = luz
		z -= 6.0
		n += 1


# ---------- Figura del fondo ----------

func _crear_figura() -> void:
	figura = Node3D.new()
	figura.position = Vector3(0.0, 0.0, -LARGO + 2.5)
	add_child(figura)

	var cuerpo := CSGCylinder3D.new()
	cuerpo.radius = 0.28
	cuerpo.height = 1.5
	cuerpo.position.y = 0.75
	cuerpo.material = mat_negro
	figura.add_child(cuerpo)

	var cabeza := CSGSphere3D.new()
	cabeza.radius = 0.2
	cabeza.position.y = 1.7
	cabeza.material = mat_negro
	figura.add_child(cabeza)


# ---------- Oficina, baño y sala de reuniones ----------
# Todo queda a la izquierda del pasillo (x negativo).
#
#   Vista desde arriba (el pasillo está a la derecha):
#
#     z = -7   +---------+
#              |  BAÑO   |
#     z = -11  +----D----+------------+
#              |      OFICINA         D <- puerta principal (z = -13.4)
#     z = -16  +--------------D------+
#              |   SALA DE REUNIONES |
#     z = -22  +---------------------+

func _crear_oficina() -> void:
	var h := ALTO_OF
	var yc := h / 2.0

	# Pisos
	_csg(Vector3(-5.45, -0.1, -8.95), Vector3(3.9, 0.2, 4.3), mat_piso_bano)     # baño
	_csg(Vector3(-7.2, -0.1, -13.7), Vector3(7.4, 0.2, 5.2), mat_piso_of)        # oficina
	_csg(Vector3(-7.2, -0.1, -19.45), Vector3(7.4, 0.2, 6.3), mat_piso_reu)      # sala de reuniones

	# Techos
	_csg(Vector3(-5.55, h + 0.1, -9.0), Vector3(3.7, 0.2, 4.4), mat_techo_of)    # baño
	_csg(Vector3(-7.3, h + 0.1, -16.9), Vector3(7.2, 0.2, 11.4), mat_techo_of)   # oficina y sala

	# Paredes del baño
	_muro(Vector3(-5.55, yc, -6.9), Vector3(3.7, h, 0.2), mat_azulejo)            # norte
	_muro(Vector3(-7.3, yc, -9.0), Vector3(0.2, h, 4.4), mat_azulejo)             # oeste

	# Pared entre baño y oficina (con hueco para la puerta del baño)
	_pared_x_con_puerta(-11.1, -3.7, -7.4, -5.0, 1.0, h, mat_pared_of)
	# Fachada de la oficina: puerta de entrada desde afuera y una ventana
	_fachada(h)
	# Pared entre oficina y sala de reuniones (con hueco para su puerta)
	_pared_x_con_puerta(-16.3, -3.7, -10.9, -8.5, 1.0, h, mat_pared_of)

	# Pared oeste y pared sur (oficina + sala)
	_muro(Vector3(-10.8, yc, -16.9), Vector3(0.2, h, 11.4), mat_pared_of)
	_muro(Vector3(-7.3, yc, -22.5), Vector3(7.2, h, 0.2), mat_pared_of)

	# Puertas (bisagra, largo, si va a lo largo de X, ángulo al abrir)
	_puerta(Vector3(-3.6, 0.0, -12.8), 1.2, false, 90.0)    # principal: pasillo -> oficina
	_puerta(Vector3(-5.5, 0.0, -11.1), 1.0, true, -90.0)    # baño (abre hacia adentro del baño)
	_puerta(Vector3(-9.0, 0.0, -16.3), 1.0, true, 90.0)     # sala de reuniones
	_puerta(Vector3(-8.9, 0.0, -11.1), 1.0, true, 90.0)     # entrada desde afuera (abre hacia la oficina)

	# Luces
	_luz_interior(Vector3(-7.3, 2.5, -13.7), 7.0, 1.2)                # oficina
	_luz_interior(Vector3(-7.3, 2.5, -19.5), 7.0, 1.2)                # sala de reuniones
	luz_bano = _luz_interior(Vector3(-5.5, 2.5, -9.0), 5.0, 1.0)      # baño

	# Carteles
	_cartel("OFICINA", Vector3(-3.45, 2.65, -13.4), 90.0)
	_cartel("BAÑO", Vector3(-5.0, 2.6, -11.25), 180.0)
	_cartel("SALA DE REUNIONES", Vector3(-8.5, 2.6, -16.15), 0.0)

	# Muebles de la oficina
	_escritorio(Vector3(-10.2, 0.0, -12.3), 90.0)
	_escritorio(Vector3(-10.2, 0.0, -14.7), 90.0)
	Fisica.crear_prop(self, Vector3(-4.2, 0.0, -15.7), 0.0, "archivero",
		[{"pos": Vector3(0, 0.7, 0), "tam": Vector3(0.5, 1.4, 0.6), "mat": mat_metal}])   # archivero (70 kg)

	# Baño
	_solido(self, Vector3(-6.65, 0.2, -8.0), Vector3(0.55, 0.4, 0.4), mat_blanco)    # inodoro
	_solido(self, Vector3(-7.0, 0.55, -8.0), Vector3(0.2, 0.5, 0.4), mat_blanco)     # tanque
	_solido(self, Vector3(-5.0, 0.4, -7.3), Vector3(0.25, 0.8, 0.25), mat_blanco)    # pie de la pileta
	_solido(self, Vector3(-5.0, 0.85, -7.3), Vector3(0.55, 0.12, 0.4), mat_blanco)   # pileta
	_visual(self, Vector3(-5.0, 1.6, -7.04), Vector3(0.7, 0.9, 0.03), mat_espejo)    # espejo

	# Sala de reuniones: mesa, sillas y pizarra
	_solido(self, Vector3(-7.2, 0.74, -19.4), Vector3(3.4, 0.07, 1.3), mat_mueble)
	_solido(self, Vector3(-7.2, 0.36, -19.4), Vector3(2.8, 0.72, 0.5), mat_mueble)
	for x in [-8.2, -7.2, -6.2]:
		_silla(self, Vector3(x, 0.0, -18.4), 0.0)
		_silla(self, Vector3(x, 0.0, -20.4), 180.0)
	_silla(self, Vector3(-9.25, 0.0, -19.4), -90.0)
	_silla(self, Vector3(-5.15, 0.0, -19.4), 90.0)

	_visual(self, Vector3(-10.66, 1.6, -19.4), Vector3(0.04, 1.2, 2.6), mat_pizarra)
	_cartel("STOCK A-14-03\nSISTEMA 48 / FISICO 46\n¿QUIÉN LO MOVIÓ?", Vector3(-10.63, 1.6, -19.4), 90.0, 40, Color(0.10, 0.10, 0.18))


# Pared norte de la oficina, del lado de afuera: puerta de entrada (x -8.9 a -7.9)
# y ventana (x -10.5 a -9.3, y 0.9 a 2.0).
func _fachada(h: float) -> void:
	var z := -11.1
	_muro(Vector3(-7.65, h / 2.0, z), Vector3(0.5, h, 0.2), mat_fachada)                 # al este de la puerta
	_muro(Vector3(-8.4, PUERTA_ALTO + (h - PUERTA_ALTO) / 2.0, z), Vector3(1.0, h - PUERTA_ALTO, 0.2), mat_fachada)   # arriba de la puerta
	_muro(Vector3(-10.7, h / 2.0, z), Vector3(0.4, h, 0.2), mat_fachada)                 # oeste de la ventana
	_muro(Vector3(-9.9, 0.45, z), Vector3(1.2, 0.9, 0.2), mat_fachada)                   # bajo la ventana
	_muro(Vector3(-9.9, 2.0 + (h - 2.0) / 2.0, z), Vector3(1.2, h - 2.0, 0.2), mat_fachada)   # sobre la ventana
	_muro(Vector3(-9.1, h / 2.0, z), Vector3(0.4, h, 0.2), mat_fachada)                  # entre ventana y puerta
	_solido(self, Vector3(-9.9, 1.45, z), Vector3(1.22, 1.12, 0.04), mat_vidrio, "vidrio")


# Pared que va a lo largo de X (en la altura z), con un hueco para una puerta.
# x_a = extremo este (más cerca del pasillo), x_b = extremo oeste.
func _pared_x_con_puerta(z: float, x_a: float, x_b: float, x_puerta: float, ancho: float, alto: float, mat: Material) -> void:
	var borde_e := x_puerta + ancho / 2.0
	var borde_o := x_puerta - ancho / 2.0
	_muro(Vector3((x_a + borde_e) / 2.0, alto / 2.0, z), Vector3(x_a - borde_e, alto, 0.2), mat)
	_muro(Vector3((borde_o + x_b) / 2.0, alto / 2.0, z), Vector3(borde_o - x_b, alto, 0.2), mat)
	var alto_din := alto - PUERTA_ALTO
	_muro(Vector3(x_puerta, PUERTA_ALTO + alto_din / 2.0, z), Vector3(ancho, alto_din, 0.2), mat)


# Puerta que se abre con la tecla E.
# bisagra = punto donde gira. Si a_lo_largo_de_x es true, la hoja se extiende hacia +X;
# si es false, se extiende hacia -Z. "angulo" es cuánto gira al abrirse.
func _puerta(bisagra: Vector3, largo: float, a_lo_largo_de_x: bool, angulo: float) -> void:
	var pivote := Node3D.new()
	pivote.position = bisagra
	add_child(pivote)

	var tam: Vector3
	var pos: Vector3
	if a_lo_largo_de_x:
		tam = Vector3(largo, PUERTA_ALTO, 0.06)
		pos = Vector3(largo / 2.0, PUERTA_ALTO / 2.0, 0.0)
	else:
		tam = Vector3(0.06, PUERTA_ALTO, largo)
		pos = Vector3(0.0, PUERTA_ALTO / 2.0, -largo / 2.0)
	_solido(pivote, pos, tam, mat_puerta, "puerta")

	pivote.set_meta("centro", bisagra + Vector3(pos.x, 1.0, pos.z))
	pivote.set_meta("angulo", angulo)
	pivote.set_meta("abierta", false)
	puertas.append(pivote)


func _puerta_cercana() -> Node3D:
	if jugador == null:
		return null
	var mejor: Node3D = null
	var mejor_dist := 2.2
	var ojos := jugador.global_position + Vector3(0.0, 1.0, 0.0)
	for p in puertas:
		var centro: Vector3 = p.get_meta("centro")
		var d := ojos.distance_to(centro)
		if d < mejor_dist:
			mejor_dist = d
			mejor = p
	return mejor


func _alternar_puerta(p: Node3D) -> void:
	var abierta: bool = not p.get_meta("abierta")
	p.set_meta("abierta", abierta)
	var anterior = p.get_meta("tween", null)
	if anterior is Tween and anterior.is_valid():
		anterior.kill()
	var destino: float = float(p.get_meta("angulo")) if abierta else 0.0
	var t := create_tween()
	t.tween_property(p, "rotation_degrees:y", destino, 0.6).set_trans(Tween.TRANS_SINE)
	p.set_meta("tween", t)


func _luz_interior(pos: Vector3, rango: float, energia: float) -> OmniLight3D:
	var luz := OmniLight3D.new()
	luz.position = pos
	luz.omni_range = rango
	luz.light_energy = energia
	luz.light_color = Color(0.85, 0.95, 1.0)
	luz.shadow_enabled = SOMBRAS
	add_child(luz)
	_visual(self, Vector3(pos.x, ALTO_OF - 0.05, pos.z), Vector3(1.2, 0.06, 0.3), mat_lampara)
	return luz


func _cartel(texto: String, pos: Vector3, giro: float, tam := 56, color := Color(0.92, 0.90, 0.80)) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = tam
	l.pixel_size = 0.004
	l.modulate = color
	l.position = pos
	l.rotation_degrees.y = giro
	add_child(l)


# Escritorio con monitor y silla. El monitor mira hacia +Z (lado de la silla).
func _escritorio(pos: Vector3, giro: float) -> void:
	var raiz := Node3D.new()
	raiz.position = pos
	raiz.rotation_degrees.y = giro
	add_child(raiz)
	_solido(raiz, Vector3(0, 0.74, 0), Vector3(1.6, 0.05, 0.8), mat_mueble)        # tapa
	_solido(raiz, Vector3(-0.72, 0.36, 0), Vector3(0.06, 0.72, 0.7), mat_mueble)   # lateral
	_solido(raiz, Vector3(0.72, 0.36, 0), Vector3(0.06, 0.72, 0.7), mat_mueble)    # lateral
	# Monitor: prop de 5 kg apoyado en la tapa (Hark, física)
	Fisica.crear_prop(raiz, Vector3(0, 0.765, -0.2), 0.0, "monitor", [
		{"pos": Vector3(0, 0.015, 0), "tam": Vector3(0.18, 0.03, 0.14), "mat": mat_negro},          # base
		{"pos": Vector3(0, 0.075, 0), "tam": Vector3(0.04, 0.1, 0.04), "mat": mat_negro, "col": false},   # soporte
		{"pos": Vector3(0, 0.275, 0), "tam": Vector3(0.55, 0.34, 0.03), "mat": mat_pantalla},       # pantalla
	])
	_silla(raiz, Vector3(0, 0, 0.85), 0.0)


# Silla: mira hacia -Z (el respaldo queda del lado +Z).
# Hark (física): es UN prop de 7 kg (fisica/perfiles/silla.tres). Quieta no
# cuesta nada; si la tocás (vos, un empleado, el montacargas) se despierta,
# se corre y gira un poco. Base de 5 rayos (visual) y una caja envolvente
# abajo para que no te subas arriba de la base al caminar.
func _silla(padre: Node3D, pos: Vector3, giro: float) -> void:
	Fisica.crear_prop(padre, pos, giro, "silla", [
		{"pos": Vector3(0, 0.45, 0), "tam": Vector3(0.45, 0.06, 0.45), "mat": mat_silla},       # asiento
		{"pos": Vector3(0, 0.75, 0.2), "tam": Vector3(0.45, 0.5, 0.06), "mat": mat_silla},      # respaldo
		{"pos": Vector3(0, 0.24, 0), "tam": Vector3(0.06, 0.4, 0.06), "mat": mat_silla, "col": false},   # pata
		{"pos": Vector3(0, 0.03, 0), "tam": Vector3(0.56, 0.04, 0.07), "mat": mat_silla, "col": false},  # base
		{"pos": Vector3(0, 0.03, 0), "tam": Vector3(0.07, 0.04, 0.56), "mat": mat_silla, "col": false},
		{"pos": Vector3(0, 0.21, 0), "tam": Vector3(0.5, 0.42, 0.5), "oculta": true},           # envolvente de abajo
	])


# Cajas de cartón sueltas (props: 3 a 12 kg). Se empujan con el cuerpo.
func _crear_cajas_sueltas() -> void:
	var lista := [
		# oficina, al lado del archivero (una arriba de dos)
		[Vector3(-5.0, 0.0, -15.85), Vector3(0.5, 0.35, 0.4), "caja_mediana", 5.0],
		[Vector3(-5.55, 0.0, -15.85), Vector3(0.5, 0.35, 0.4), "caja_mediana", -8.0],
		[Vector3(-5.27, 0.35, -15.85), Vector3(0.4, 0.3, 0.3), "caja_chica", 12.0],
		# sala de reuniones, en el rincón
		[Vector3(-10.2, 0.0, -21.9), Vector3(0.4, 0.3, 0.3), "caja_chica", 20.0],
		[Vector3(-9.7, 0.0, -21.95), Vector3(0.5, 0.35, 0.4), "caja_mediana", 0.0],
		# depósito, contra la pared de atrás
		[Vector3(0.9, 0.0, -0.75), Vector3(0.5, 0.35, 0.4), "caja_mediana", 3.0],
		[Vector3(0.35, 0.0, -0.75), Vector3(0.5, 0.35, 0.4), "caja_mediana", -4.0],
		[Vector3(0.62, 0.35, -0.75), Vector3(0.4, 0.3, 0.3), "caja_chica", 9.0],
	]
	var i := 0
	for c in lista:
		var tam: Vector3 = c[1]
		var mat := mat_carton_a if i % 2 == 0 else mat_carton_b
		Fisica.crear_prop(self, c[0], c[3], c[2], [{"pos": Vector3(0, tam.y / 2.0, 0), "tam": tam, "mat": mat}])
		i += 1


# ---------- Exterior (explanada, fachada, cerco) ----------

func _crear_exterior() -> void:
	var ext := Node3D.new()
	ext.set_script(load("res://Exterior.gd"))
	add_child(ext)


# ---------- Jugador ----------

func _crear_jugador() -> void:
	jugador = CharacterBody3D.new()
	jugador.set_script(load("res://player.gd"))
	jugador.position = Vector3(-8.4, 0.05, -2.0)   # arranca afuera, mirando la entrada de la oficina
	add_child(jugador)


# ---------- HUD ----------

func _etiqueta(texto: String, tamanio := 22) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tamanio)
	l.add_theme_color_override("font_color", Color(0.95, 0.94, 0.84))
	return l


func _crear_hud() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 1
	add_child(capa)

	# Arriba a la derecha: reloj
	etiqueta_reloj = _etiqueta("TURNO NOCHE  03:12:00")
	etiqueta_reloj.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	etiqueta_reloj.offset_left = -380
	etiqueta_reloj.offset_right = -30
	etiqueta_reloj.offset_top = 22
	etiqueta_reloj.offset_bottom = 60
	etiqueta_reloj.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	capa.add_child(etiqueta_reloj)

	# Abajo a la izquierda: el pedido y la diferencia de stock
	var pedido := _etiqueta("PEDIDO 0472 / UBIC A-14-03\nSISTEMA: 48 u.  |  FISICO: 46 u.", 20)
	pedido.add_theme_color_override("font_color", Color(0.94, 0.72, 0.29))
	pedido.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pedido.offset_left = 30
	pedido.offset_right = 600
	pedido.offset_top = -90
	pedido.offset_bottom = -24
	capa.add_child(pedido)

	# Abajo al centro: aviso de puerta (solo aparece cuando estás cerca)
	etiqueta_aviso = _etiqueta("", 22)
	etiqueta_aviso.add_theme_color_override("font_color", Color(0.94, 0.72, 0.29))
	etiqueta_aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	etiqueta_aviso.offset_left = -200
	etiqueta_aviso.offset_right = 200
	etiqueta_aviso.offset_top = -130
	etiqueta_aviso.offset_bottom = -90
	etiqueta_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta_aviso.visible = false
	capa.add_child(etiqueta_aviso)

	# Abajo a la derecha: controles
	var ayuda := _etiqueta("WASD mover | Shift correr | Espacio saltar | C cámara | E puertas | Esc mouse", 14)
	ayuda.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ayuda.offset_left = -640
	ayuda.offset_right = -20
	ayuda.offset_top = -40
	ayuda.offset_bottom = -12
	ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	capa.add_child(ayuda)
