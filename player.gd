extends CharacterBody3D
# Jugador: WASD para moverse, mouse para mirar, Shift para correr,
# Espacio para saltar, C para cambiar entre primera y tercera persona,
# Esc para soltar/capturar el mouse.
# El muñeco es un operario genérico de depósito (casco, chaleco reflectivo,
# jeans y botas), armado por código igual que el resto del juego.

const VEL := 3.5
const VEL_CORRER := 6.0
const SALTO := 4.5
const SENSIBILIDAD := 0.0025
const ALTURA_OJOS := 1.6
const DIST_TERCERA := 3.0              # distancia de la cámara en tercera persona
const HOMBRO := Vector3(0.45, 0.0, 0.0) # cámara un poco corrida al hombro derecho

var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camara: Camera3D
var pivote: Node3D          # sube/baja la mirada
var brazo: SpringArm3D      # aleja la cámara sin atravesar paredes
var tercera_persona := false
var sin_salto := false      # Tareas.gd lo prende mientras llevás la paletera
var vel_deseada := Vector3.ZERO   # Hark (física): a dónde querés ir, antes de chocar (ActivadorFisica empuja con esto)

var modelo: Node3D
var pierna_izq: Node3D
var pierna_der: Node3D
var brazo_izq: Node3D
var brazo_der: Node3D
var mallas: Array[MeshInstance3D] = []
var paso := 0.0


func _ready() -> void:
	var col := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.35
	capsula.height = 1.8
	col.shape = capsula
	col.position.y = 0.9
	add_child(col)

	pivote = Node3D.new()
	pivote.position.y = ALTURA_OJOS
	add_child(pivote)

	brazo = SpringArm3D.new()
	brazo.spring_length = 0.0
	brazo.margin = 0.2
	brazo.add_excluded_object(get_rid())
	pivote.add_child(brazo)

	camara = Camera3D.new()
	camara.fov = 75.0
	camara.current = true
	brazo.add_child(camara)

	_armar_operario()
	_aplicar_camara()

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	# Cuando subís al montacargas el jugador se apaga: escondemos el muñeco
	if modelo == null:
		return
	if what == NOTIFICATION_DISABLED:
		modelo.visible = false
	elif what == NOTIFICATION_ENABLED:
		modelo.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * SENSIBILIDAD)
		pivote.rotate_x(-event.relative.y * SENSIBILIDAD)
		var limite := 85.0 if not tercera_persona else 60.0
		pivote.rotation.x = clamp(pivote.rotation.x, deg_to_rad(-limite), deg_to_rad(limite))

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.keycode == KEY_C:
			tercera_persona = not tercera_persona
			_aplicar_camara()

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _aplicar_camara() -> void:
	if tercera_persona:
		brazo.spring_length = DIST_TERCERA
		brazo.position = HOMBRO
		pivote.rotation.x = clamp(pivote.rotation.x, deg_to_rad(-60.0), deg_to_rad(60.0))
	else:
		brazo.spring_length = 0.0
		brazo.position = Vector3.ZERO
	# En primera persona el muñeco no se ve, pero sigue tirando sombra
	var modo := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tercera_persona \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for m in mallas:
		m.cast_shadow = modo


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravedad * delta
	elif Input.is_physical_key_pressed(KEY_SPACE) and not sin_salto:
		velocity.y = SALTO

	var dx := 0.0
	var dz := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dz -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dz += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dx -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dx += 1.0

	var local := Vector3(dx, 0.0, dz).normalized()
	var direccion := (transform.basis * local).normalized()
	var corriendo := Input.is_physical_key_pressed(KEY_SHIFT)
	var velocidad := VEL_CORRER if corriendo else VEL

	velocity.x = move_toward(velocity.x, direccion.x * velocidad, 40.0 * delta)
	velocity.z = move_toward(velocity.z, direccion.z * velocidad, 40.0 * delta)
	vel_deseada = direccion * velocidad
	move_and_slide()

	_animar(delta, local)


# ---------- Animación simple de caminar ----------

func _animar(delta: float, local: Vector3) -> void:
	var rapidez := Vector2(velocity.x, velocity.z).length()
	# El muñeco gira hacia donde camina (de costado o para atrás también)
	if local.length() > 0.1:
		var objetivo := atan2(-local.x, -local.z)
		modelo.rotation.y = lerp_angle(modelo.rotation.y, objetivo, 10.0 * delta)
	if rapidez > 0.2 and is_on_floor():
		paso += delta * rapidez * 2.6
		var giro := sin(paso) * clampf(rapidez / VEL, 0.0, 1.4) * 0.6
		pierna_izq.rotation.x = giro
		pierna_der.rotation.x = -giro
		brazo_izq.rotation.x = -giro * 0.8
		brazo_der.rotation.x = giro * 0.8
	else:
		for p in [pierna_izq, pierna_der, brazo_izq, brazo_der]:
			p.rotation.x = lerpf(p.rotation.x, 0.0, 10.0 * delta)
	if not is_on_floor():
		# En el aire: brazos un poco abiertos
		brazo_izq.rotation.z = lerpf(brazo_izq.rotation.z, 0.4, 8.0 * delta)
		brazo_der.rotation.z = lerpf(brazo_der.rotation.z, -0.4, 8.0 * delta)
	else:
		brazo_izq.rotation.z = lerpf(brazo_izq.rotation.z, 0.0, 8.0 * delta)
		brazo_der.rotation.z = lerpf(brazo_der.rotation.z, 0.0, 8.0 * delta)


# ---------- El operario ----------

func _mat(color: Color, rugosidad := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	return m


func _caja(padre: Node3D, pos: Vector3, tam: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	mallas.append(mi)
	return mi


func _esfera(padre: Node3D, pos: Vector3, radio: float, alto: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radio
	sm.height = alto
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	mallas.append(mi)
	return mi


# Articulación: un Node3D en el hombro o la cadera, para que gire desde ahí
func _articulacion(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	modelo.add_child(n)
	return n


func _armar_operario() -> void:
	var piel := _mat(Color(0.80, 0.62, 0.48), 0.7)
	var jean := _mat(Color(0.16, 0.22, 0.36))
	var remera := _mat(Color(0.30, 0.31, 0.33))
	var chaleco := _mat(Color(1.00, 0.45, 0.05), 0.6)
	var reflectivo := _mat(Color(0.85, 0.87, 0.88), 0.25)
	reflectivo.emission_enabled = true
	reflectivo.emission = Color(0.8, 0.82, 0.85)
	reflectivo.emission_energy_multiplier = 0.35
	reflectivo.metallic = 0.6
	var bota := _mat(Color(0.10, 0.08, 0.06), 0.6)
	var puntera := _mat(Color(0.35, 0.28, 0.18), 0.6)
	var casco := _mat(Color(0.98, 0.80, 0.08), 0.35)
	var guante := _mat(Color(0.85, 0.82, 0.70))
	var negro := _mat(Color(0.04, 0.04, 0.05), 0.6)
	var credencial := _mat(Color(0.92, 0.92, 0.90), 0.5)

	modelo = Node3D.new()
	add_child(modelo)
	# Todo mira hacia -Z (adelante)

	# Piernas (giran desde la cadera, a 0.95 m)
	pierna_izq = _articulacion(Vector3(-0.12, 0.95, 0.0))
	pierna_der = _articulacion(Vector3(0.12, 0.95, 0.0))
	for p in [pierna_izq, pierna_der]:
		_caja(p, Vector3(0, -0.42, 0), Vector3(0.17, 0.80, 0.19), jean)
		_caja(p, Vector3(0, -0.88, -0.04), Vector3(0.19, 0.14, 0.30), bota)
		_caja(p, Vector3(0, -0.90, -0.17), Vector3(0.18, 0.10, 0.06), puntera)  # puntera de acero

	# Cadera y cinturón
	_caja(modelo, Vector3(0, 0.98, 0), Vector3(0.42, 0.14, 0.23), jean)
	_caja(modelo, Vector3(0, 1.04, 0), Vector3(0.43, 0.05, 0.24), negro)

	# Torso: remera gris y chaleco naranja encima
	_caja(modelo, Vector3(0, 1.28, 0), Vector3(0.40, 0.46, 0.21), remera)
	_caja(modelo, Vector3(0, 1.27, 0), Vector3(0.43, 0.42, 0.24), chaleco)
	# Franjas reflectivas: dos horizontales y los tiradores
	for y in [1.14, 1.24]:
		_caja(modelo, Vector3(0, y, 0), Vector3(0.44, 0.035, 0.25), reflectivo)
	for x in [-0.11, 0.11]:
		_caja(modelo, Vector3(x, 1.38, -0.123), Vector3(0.04, 0.22, 0.01), reflectivo)
		_caja(modelo, Vector3(x, 1.38, 0.123), Vector3(0.04, 0.22, 0.01), reflectivo)
	# Credencial colgando y radio en el pecho
	_caja(modelo, Vector3(-0.09, 1.30, -0.13), Vector3(0.07, 0.09, 0.01), credencial)
	_caja(modelo, Vector3(0.12, 1.36, -0.13), Vector3(0.05, 0.09, 0.03), negro)
	# Espalda: cartel del depósito
	var l := Label3D.new()
	l.text = "DEPOSITO"
	l.font_size = 40
	l.pixel_size = 0.0028
	l.modulate = Color(0.08, 0.08, 0.08)
	l.position = Vector3(0, 1.33, 0.126)
	l.rotation_degrees.y = 180.0
	modelo.add_child(l)

	# Hombros
	_caja(modelo, Vector3(0, 1.48, 0), Vector3(0.46, 0.06, 0.22), remera)

	# Brazos (giran desde el hombro, a 1.47 m)
	brazo_izq = _articulacion(Vector3(-0.27, 1.47, 0.0))
	brazo_der = _articulacion(Vector3(0.27, 1.47, 0.0))
	for b in [brazo_izq, brazo_der]:
		_caja(b, Vector3(0, -0.11, 0), Vector3(0.12, 0.22, 0.13), remera)     # manga
		_caja(b, Vector3(0, -0.33, 0), Vector3(0.10, 0.24, 0.10), piel)       # antebrazo
		_caja(b, Vector3(0, -0.50, 0), Vector3(0.11, 0.11, 0.11), guante)     # guante de trabajo

	# Cuello y cabeza
	_caja(modelo, Vector3(0, 1.55, 0), Vector3(0.10, 0.06, 0.10), piel)
	_esfera(modelo, Vector3(0, 1.67, 0), 0.115, 0.26, piel)
	# Ojos (para saber dónde mira)
	for x in [-0.045, 0.045]:
		_caja(modelo, Vector3(x, 1.69, -0.108), Vector3(0.025, 0.018, 0.01), negro)
	# Casco amarillo con visera
	_esfera(modelo, Vector3(0, 1.74, 0), 0.135, 0.17, casco)
	_caja(modelo, Vector3(0, 1.72, -0.13), Vector3(0.20, 0.02, 0.09), casco)
	_caja(modelo, Vector3(0, 1.82, 0), Vector3(0.03, 0.03, 0.24), casco)    # nervio del casco
