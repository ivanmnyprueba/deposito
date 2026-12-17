extends CharacterBody3D
# Montacargas Hangcha (naranja). E = subir/bajar, WASD = manejar,
# R / F = subir y bajar las horquillas. Se arma todo por código.

const VEL_MAX := 5.0
const VEL_ATRAS := 3.0
const ACEL := 4.0
const FRENADO := 6.0
const GIRO := 1.3
const ALTURA_MAX := 2.2

var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var jugador: CharacterBody3D
var camara: Camera3D
var carro: Node3D
var aviso: Label
var conduciendo := false
var vel := 0.0
var altura := 0.0

var mat_naranja: StandardMaterial3D
var mat_gris: StandardMaterial3D
var mat_negro: StandardMaterial3D
var mat_acero: StandardMaterial3D


func _ready() -> void:
	position = Vector3(-1.0, 0.05, -20.0)
	rotation_degrees.y = 12.0
	_armar()
	_crear_aviso()
	# Esperamos un cuadro para que main.gd ya haya creado al jugador
	await get_tree().process_frame
	jugador = get_parent().get("jugador")


func _process(_delta: float) -> void:
	if aviso == null or jugador == null:
		return
	if conduciendo:
		aviso.visible = true
		aviso.text = "W/S acelerar | A/D girar | R/F horquillas | E bajarte"
	elif _cerca():
		aviso.visible = true
		aviso.text = "[E] subir al montacargas"
	else:
		aviso.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if jugador == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if conduciendo:
			_bajar()
		elif _cerca():
			_subir()
	if not conduciendo:
		return
	# Mientras manejás, el jugador está apagado: acá manejamos mouse y Esc
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camara.rotation.y = clampf(camara.rotation.y - event.relative.x * 0.0025, deg_to_rad(-100.0), deg_to_rad(100.0))
		camara.rotation.x = clampf(camara.rotation.x - event.relative.y * 0.0025, deg_to_rad(-60.0), deg_to_rad(60.0))


func _physics_process(delta: float) -> void:
	if conduciendo:
		var gas := 0.0
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			gas += 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			gas -= 1.0
		var giro := 0.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			giro += 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			giro -= 1.0

		if gas != 0.0:
			var meta := VEL_MAX if gas > 0.0 else -VEL_ATRAS
			vel = move_toward(vel, meta, ACEL * delta)
		else:
			vel = move_toward(vel, 0.0, FRENADO * delta)
		# Gira solo si se está moviendo (como un vehículo de verdad)
		rotate_y(giro * GIRO * delta * clampf(vel / 2.5, -1.0, 1.0))

		# Horquillas
		if Input.is_physical_key_pressed(KEY_R):
			altura += 0.8 * delta
		if Input.is_physical_key_pressed(KEY_F):
			altura -= 0.8 * delta
		altura = clampf(altura, 0.0, ALTURA_MAX)
		carro.position.y = altura
	else:
		vel = move_toward(vel, 0.0, FRENADO * delta)

	var adelante := -global_transform.basis.z
	velocity.x = adelante.x * vel
	velocity.z = adelante.z * vel
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravedad * delta
	move_and_slide()
	# Si choca contra algo, la velocidad real baja y el montacargas frena
	vel = get_real_velocity().dot(adelante)

	if conduciendo and jugador:
		jugador.global_position = global_position + Vector3(0.0, 0.05, 0.0)


func _cerca() -> bool:
	return jugador.global_position.distance_to(global_position) < 2.6


func _subir() -> void:
	conduciendo = true
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	jugador.collision_layer = 0
	jugador.collision_mask = 0
	camara.rotation = Vector3.ZERO
	camara.current = true


func _bajar() -> void:
	conduciendo = false
	vel = 0.0
	# Te baja por el costado que queda más cerca del centro del pasillo
	var lado := global_transform.basis.x * 1.4
	var a := global_position + lado
	var b := global_position - lado
	jugador.global_position = (a if abs(a.x) < abs(b.x) else b) + Vector3(0.0, 0.05, 0.0)
	jugador.rotation.y = rotation.y
	jugador.velocity = Vector3.ZERO
	jugador.collision_layer = 1
	jugador.collision_mask = 1
	jugador.process_mode = Node.PROCESS_MODE_INHERIT
	var cam = jugador.get("camara")
	if cam:
		cam.current = true


# ---------- Armado del modelo ----------

func _mat(color: Color, rugosidad := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	return m


func _caja(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)


func _cilindro(pos: Vector3, radio: float, alto: float, mat: Material, rot: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radio
	cm.bottom_radius = radio
	cm.height = alto
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	add_child(mi)


func _cartel(texto: String, pos: Vector3, giro: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = texto
	l.font_size = 48
	l.pixel_size = 0.003
	l.modulate = color
	l.position = pos
	l.rotation_degrees.y = giro
	add_child(l)


func _armar() -> void:
	mat_naranja = _mat(Color(0.92, 0.45, 0.08), 0.5)
	mat_gris = _mat(Color(0.18, 0.19, 0.20), 0.7)
	mat_negro = _mat(Color(0.03, 0.03, 0.03), 0.9)
	mat_acero = _mat(Color(0.55, 0.57, 0.60), 0.4)

	# Colisión (una sola caja baja que incluye las horquillas)
	var col := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(1.1, 1.0, 3.3)
	col.shape = caja
	col.position = Vector3(0.0, 0.5, -0.05)
	add_child(col)

	# Carrocería
	_caja(self, Vector3(0, 0.55, 0.35), Vector3(1.1, 0.7, 1.7), mat_naranja)    # chasis
	_caja(self, Vector3(0, 0.65, 1.35), Vector3(1.1, 0.9, 0.5), mat_gris)       # contrapeso
	_caja(self, Vector3(0, 0.95, -0.35), Vector3(0.7, 0.3, 0.5), mat_naranja)   # tablero
	_caja(self, Vector3(0, 0.96, 0.5), Vector3(0.5, 0.12, 0.5), mat_negro)      # asiento
	_caja(self, Vector3(0, 1.3, 0.78), Vector3(0.5, 0.55, 0.08), mat_negro)     # respaldo
	_caja(self, Vector3(0, 1.1, -0.1), Vector3(0.05, 0.4, 0.05), mat_gris)      # columna del volante
	_cilindro(Vector3(0, 1.32, -0.1), 0.14, 0.03, mat_negro, Vector3(-30, 0, 0)) # volante

	# Techo de protección
	for sx in [-0.5, 0.5]:
		_caja(self, Vector3(sx, 1.5, -0.5), Vector3(0.05, 1.2, 0.05), mat_gris)
		_caja(self, Vector3(sx, 1.5, 0.95), Vector3(0.05, 1.2, 0.05), mat_gris)
	_caja(self, Vector3(0, 2.1, 0.225), Vector3(1.2, 0.05, 1.6), mat_gris)

	# Ruedas
	for sx in [-1.0, 1.0]:
		_cilindro(Vector3(sx * 0.52, 0.32, -0.25), 0.32, 0.22, mat_negro, Vector3(0, 0, 90))
		_cilindro(Vector3(sx * 0.52, 0.26, 1.0), 0.26, 0.22, mat_negro, Vector3(0, 0, 90))

	# Mástil
	for sx in [-0.32, 0.32]:
		_caja(self, Vector3(sx, 1.2, -0.95), Vector3(0.08, 2.4, 0.1), mat_gris)
	_caja(self, Vector3(0, 2.4, -0.95), Vector3(0.72, 0.08, 0.1), mat_gris)

	# Horquillas (esto es lo que sube y baja)
	carro = Node3D.new()
	carro.position = Vector3(0, 0, -1.05)
	add_child(carro)
	_caja(carro, Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.05), mat_acero)
	for sx in [-0.3, 0.3]:
		_caja(carro, Vector3(sx, 0.04, -0.5), Vector3(0.12, 0.06, 1.0), mat_acero)

	# Luz delantera
	var foco := SpotLight3D.new()
	foco.position = Vector3(0, 0.9, -1.0)
	foco.rotation_degrees.x = -5.0
	foco.spot_range = 14.0
	foco.spot_angle = 30.0
	foco.light_energy = 2.5
	foco.light_color = Color(1.0, 0.92, 0.75)
	add_child(foco)

	# Cámara del conductor (se activa al subir)
	camara = Camera3D.new()
	camara.position = Vector3(0, 1.55, 0.5)
	camara.fov = 75.0
	add_child(camara)

	# Letras
	_cartel("HANGCHA", Vector3(0, 0.7, 1.62), 0.0, Color(0.95, 0.5, 0.1))
	_cartel("HANGCHA", Vector3(0.56, 0.6, 0.35), 90.0, Color(0.1, 0.1, 0.1))
	_cartel("HANGCHA", Vector3(-0.56, 0.6, 0.35), -90.0, Color(0.1, 0.1, 0.1))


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
	aviso.offset_top = -170
	aviso.offset_bottom = -130
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso.visible = false
	capa.add_child(aviso)
