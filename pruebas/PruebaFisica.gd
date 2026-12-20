extends Node3D
# Escena de prueba de la física de logística (res://pruebas/PruebaFisica.tscn).
# No toca el juego: se abre sola o con F9 desde el juego (y F9 vuelve).
#
# Controles: WASD caminar (empujás con el cuerpo), clic izq = golpe con la mano
# donde mirás, clic der = soltar una caja desde 3 m donde mirás,
# 1-4 = tirar caja chica/mediana/grande/pesada adelante, R = reiniciar, F9 = volver.
#
# Estaciones (de izquierda a derecha, mirando al frente):
#  1 caja sola | 2 cajas de distinto peso | 3 palet vacío | 4 palet cargado (film)
#  5 palet con cajas sueltas bien apiladas | 6 pila alta desalineada (inestable)
#  7 estante con cajas en el borde | 8 caja que cae sobre otra

const GOLPE := 60.0          # N·s del clic izquierdo
const SEP := 4.0             # metros entre estaciones

var jugador: CharacterBody3D        # el ActivadorFisica lo busca con este nombre
var objetos := {}                    # nombre -> cuerpo o lista (lo usan los tests)
var hud: Label
var rng := RandomNumberGenerator.new()
var mat_piso: StandardMaterial3D
var mats_carton: Array = []
var mat_madera: StandardMaterial3D
var mat_film: StandardMaterial3D
var mat_heavy: StandardMaterial3D
var mat_estante: StandardMaterial3D
var con_jugador := true


func _ready() -> void:
	rng.seed = 4242
	_materiales()
	_ambiente()
	_piso()
	_estaciones()
	if con_jugador:
		jugador = CharacterBody3D.new()
		jugador.set_script(load("res://player.gd"))
		jugador.position = Vector3(SEP * 3.5, 0.05, 6.0)
		add_child(jugador)
	_hud()


func _materiales() -> void:
	mat_piso = _mat(Color(0.16, 0.30, 0.52), 0.35)
	mats_carton = [_mat(Color(0.62, 0.45, 0.27)), _mat(Color(0.55, 0.39, 0.22))]
	mat_madera = _mat(Color(0.76, 0.62, 0.42))
	mat_heavy = _mat(Color(0.75, 0.22, 0.16))
	mat_estante = _mat(Color(0.93, 0.47, 0.11), 0.6)
	mat_film = _mat(Color(0.75, 0.85, 0.9, 0.45), 0.1)
	mat_film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _mat(c: Color, r := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = r
	return m


func _ambiente() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.ambient_light_energy = 0.6
	we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-55, 30, 0)
	sol.shadow_enabled = true
	add_child(sol)


func _piso() -> void:
	var piso := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 1, 40)
	cs.shape = bs
	cs.position.y = -0.5
	piso.add_child(cs)
	Fisica.malla_caja(piso, bs.size, mat_piso, Vector3(0, -0.5, 0))
	piso.position = Vector3(SEP * 3.5, 0, 0)
	add_child(piso)


func _caja(pos: Vector3, perfil: String, tam := Fisica.CAJA_ESTIBA, giro := 0.0) -> RigidBody3D:
	var mat: Material = mat_heavy if perfil == "caja_pesada" else mats_carton[rng.randi() % 2]
	return Fisica.crear_caja(self, Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), pos), tam, perfil, mat)


func _estaciones() -> void:
	var x := 0.0
	# 1) Caja sola
	objetos["caja_sola"] = _caja(Vector3(x, 0.15, 0), "caja_mediana")
	_cartel("1 CAJA SOLA\n12 kg", Vector3(x, 1.6, 0))
	# 2) Distintos pesos, en fila
	x += SEP
	var pesos := []
	var z := -1.5
	for d in [["caja_chica", Vector3(0.3, 0.2, 0.25)], ["caja_mediana", Fisica.CAJA_ESTIBA],
			["caja_grande", Vector3(0.7, 0.45, 0.55)], ["caja_pesada", Vector3(0.5, 0.4, 0.4)]]:
		var t: Vector3 = d[1]
		pesos.append(_caja(Vector3(x, t.y / 2.0, z), d[0], t))
		z += 1.0
	objetos["pesos"] = pesos
	_cartel("2 PESOS\n3 / 12 / 25 / 40 kg", Vector3(x, 1.6, 0))
	# 3) Palet vacío
	x += SEP
	objetos["palet_vacio"] = Fisica.crear_palet(self, Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0)), mat_madera)
	_cartel("3 PALET VACIO\n22 kg", Vector3(x, 1.6, 0))
	# 4) Palet cargado (film): un solo cuerpo, 480 kg
	x += SEP
	objetos["palet_cargado"] = Fisica.crear_palet_cargado(self, Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0)),
		480.0, 1.2, mat_madera, mat_film)
	_cartel("4 PALET CARGADO\nfilm 500 kg", Vector3(x, 2.0, 0))
	# 5) Palet con cajas sueltas bien apiladas (3 capas x 4)
	x += SEP
	var pal := Fisica.crear_palet(self, Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0)), mat_madera)
	objetos["pila_buena_palet"] = pal
	objetos["pila_buena"] = Fisica.cargar_palet(pal, 3, "caja_mediana", mats_carton)
	_cartel("5 PILA BIEN ARMADA\n12 cajas sueltas", Vector3(x, 1.9, 0))
	# 6) Pila alta desalineada: columna de 6 cajas corridas
	x += SEP
	var col := []
	var y := 0.145
	for i in 6:
		# cada caja corrida ~5 cm hacia el fondo: la pila "se inclina" y el centro de masa queda al borde
		var corr := Vector3(rng.randf_range(-0.03, 0.03), 0.0, -0.05 * i)
		col.append(_caja(Vector3(x, y, 0) + corr, "caja_mediana", Fisica.CAJA_ESTIBA, rng.randf_range(-5, 5)))
		y += 0.292
	objetos["pila_mala"] = col
	_cartel("6 PILA INESTABLE\n6 cajas corridas", Vector3(x, 2.4, -1.0))
	# 7) Estante con cajas al borde
	x += SEP
	_estante(Vector3(x, 0, 0))
	var en_estante := []
	for i in 3:
		en_estante.append(_caja(Vector3(x - 0.6 + 0.6 * i, 1.5 + 0.1, 0.25), "caja_chica", Vector3(0.3, 0.2, 0.25)))
	objetos["estante"] = en_estante
	_cartel("7 ESTANTE\nempujá las cajas", Vector3(x, 2.4, 0))
	# 8) Caja que cae sobre otra
	x += SEP
	objetos["cae_abajo"] = _caja(Vector3(x, 0.145, 0), "caja_mediana")
	objetos["cae_arriba"] = _caja(Vector3(x + 0.12, 3.0, 0.05), "caja_grande", Vector3(0.7, 0.45, 0.55), 20.0)
	_cartel("8 CAIDA\n25 kg sobre 12 kg", Vector3(x, 2.4, -1.0))


func _estante(base: Vector3) -> void:
	var e := StaticBody3D.new()
	e.position = base
	add_child(e)
	var tabla := Vector3(2.0, 0.05, 0.6)
	Fisica.forma_caja(e, tabla, Vector3(0, 1.475, 0))
	Fisica.malla_caja(e, tabla, mat_estante, Vector3(0, 1.475, 0))
	for sx in [-0.95, 0.95]:
		for sz in [-0.25, 0.25]:
			var t := Vector3(0.06, 1.45, 0.06)
			Fisica.forma_caja(e, t, Vector3(sx, 0.725, sz))
			Fisica.malla_caja(e, t, mat_estante, Vector3(sx, 0.725, sz))


func _cartel(texto: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = 48
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos + Vector3(0, 0, -0.8)
	add_child(l)


func _hud() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	hud = Label.new()
	hud.position = Vector2(20, 16)
	hud.add_theme_font_size_override("font_size", 16)
	capa.add_child(hud)
	var mira := Label.new()
	mira.text = "+"
	mira.add_theme_font_size_override("font_size", 22)
	mira.set_anchors_preset(Control.PRESET_CENTER)
	capa.add_child(mira)


func _process(_d: float) -> void:
	if hud == null:
		return
	var txt := "PRUEBA DE FISICA  |  WASD empujar con el cuerpo  clic izq golpe  clic der soltar caja  1-4 tirar caja  R reiniciar  F9 volver al juego\n"
	var a := get_tree().root.get_node_or_null("ActivadorFisica")
	var n := get_tree().get_nodes_in_group(Fisica.GRUPO).size()
	if a:
		txt += "objetos: %d   despiertos: %d   congelados: %d   FPS: %d\n" % [n, a.activos, a.congelados, Engine.get_frames_per_second()]
	var h := _mirando()
	if h and h["collider"] is RigidBody3D:
		var rb := h["collider"] as RigidBody3D
		txt += "mirás: %s  %.0f kg  vel %.2f m/s  %s" % [rb.get_meta("perfil", "?"), rb.mass, rb.linear_velocity.length(), "dormido" if rb.sleeping else "despierto"]
	hud.text = txt


func _mirando() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var desde := cam.global_position
	var hasta := desde - cam.global_transform.basis.z * 8.0
	var q := PhysicsRayQueryParameters3D.create(desde, hasta)
	if jugador:
		q.exclude = [jugador.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var h := _mirando()
		if e.button_index == MOUSE_BUTTON_LEFT and h and h["collider"] is RigidBody3D:
			var rb := h["collider"] as RigidBody3D
			var dir := -get_viewport().get_camera_3d().global_transform.basis.z
			Fisica.despertar_columna(rb)
			rb.apply_impulse(dir * GOLPE, h["position"] - rb.global_position)
		elif e.button_index == MOUSE_BUTTON_RIGHT and h:
			_caja(h["position"] + Vector3(0, 3.0, 0), ["caja_chica", "caja_mediana", "caja_grande"][rng.randi() % 3],
				Fisica.CAJA_ESTIBA, rng.randf_range(0, 90))
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_R:
				get_tree().reload_current_scene()
			KEY_F9:
				get_tree().change_scene_to_file("res://main.tscn")
			KEY_1, KEY_2, KEY_3, KEY_4:
				var cam := get_viewport().get_camera_3d()
				var i: int = e.keycode - KEY_1
				var perf: String = ["caja_chica", "caja_mediana", "caja_grande", "caja_pesada"][i]
				var tam: Vector3 = [Vector3(0.3, 0.2, 0.25), Fisica.CAJA_ESTIBA, Vector3(0.7, 0.45, 0.55), Vector3(0.5, 0.4, 0.4)][i]
				var p := cam.global_position - cam.global_transform.basis.z * 1.5
				var c := _caja(p, perf, tam)
				c.linear_velocity = -cam.global_transform.basis.z * 3.0
