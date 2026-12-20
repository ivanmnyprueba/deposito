extends CharacterBody3D
# Montacargas Hangcha (naranja). E = subir/bajar.
# Manejo estilo Halo: el MOUSE apunta y el montacargas dobla solo hacia donde
# mirás. W acelera, S frena (y si ya está parado, va marcha atrás).
# Es pesado: tarda en tomar velocidad y en frenar, pero llega a la misma
# velocidad máxima. Dirección en las ruedas TRASERAS como un autoelevador de
# verdad (gira sobre el eje delantero y la cola abre). Shift = modo precisión
# (lento y fino), Espacio = freno fuerte, R / F = subir y bajar horquillas.

const VEL_MAX := 5.0          # igual que antes: no corre menos
const VEL_ATRAS := 2.6
const ACEL := 1.9             # pesado: tarda en arrancar (con palet, menos)
const FRENO := 4.2            # S mientras avanza
const FRENO_MANO := 7.5       # Espacio
const RODADO := 1.0           # suelta el acelerador y sigue rodando un poco
const VEL_PRECISION := 1.1    # tope con Shift
const EJES := 1.25            # distancia entre eje delantero y trasero
const EJE_DEL := -0.25        # z del eje delantero (pivote al doblar)
const DIR_MAX := deg_to_rad(62.0)      # ángulo máx. de las ruedas traseras, parado/lento
const DIR_MAX_RAPIDO := deg_to_rad(16.0) # a toda velocidad dobla menos (más estable)
const DIR_VEL := 1.9          # qué tan rápido gira el volante (rad/s en la rueda)
const GANANCIA := 1.7         # cuánto dobla según el ángulo entre la vista y la trompa
const SENS_MOUSE := 0.0022
const ALTURA_MAX := 6.2       # mástil triple: llega al nivel D de la nave alta
const HIDRAULICA := 0.75      # m/s de las horquillas

var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var jugador: CharacterBody3D
var camara: Camera3D
var carro: Node3D
var aviso: Label
var conduciendo := false
var vel := 0.0
var gas_actual := 0.0   # -1..1: lo que estás apretando (para empujar cosas despacio)
var altura := 0.0
var altura_tope := 2.4        # Nave.gd lo sube a 6,2 adentro de la nave (afuera el techo es bajo)
var mastil2: Node3D           # mástil interior (telescópico)
var vel_horq := 0.0
var direccion := 0.0          # ángulo actual de las ruedas traseras (rad)
var mira_yaw := 0.0           # la cámara mira al frente (o atrás en reversa)
var volante_in := 0.0         # -1..1: A / D mueven el volante
var horq_obj := 0.0           # el mouse ↕ marca a qué altura van las horquillas
var t_s := 0.0                # cuánto hace que mantenés la S
var mira_pitch := 0.0
var cabeceo := 0.0            # la cabina se va para adelante al frenar
var rolido := 0.0
var t_vib := 0.0
var acel_actual := 0.0

var ruedas_tras: Array[Node3D] = []
var ruedas_giro: Array[Node3D] = []
var volante: Node3D
var cam_base := Vector3(0, 1.55, 0.5)
# Cámara en tercera persona (C): brazo con resorte que no atraviesa paredes
const DIST_TERCERA := 5.2
var tercera := false
var pivote3: Node3D
var brazo3: SpringArm3D
var camara3: Camera3D
var conductor: Node3D

# Sonido del motor y la alarma de retroceso (se generan por código)
var audio: AudioStreamPlayer
var audio_pb: AudioStreamGeneratorPlayback
var fase_motor := 0.0
var fase_motor2 := 0.0
var fase_bip := 0.0
var t_bip := 0.0
var rpm := 0.0

var mat_naranja: StandardMaterial3D
var mat_gris: StandardMaterial3D
var mat_negro: StandardMaterial3D
var mat_acero: StandardMaterial3D


func _ready() -> void:
	# La Hangcha queda afuera, en el patio de camiones (adentro va el retráctil)
	position = Vector3(15.3, 0.05, 9.0)
	rotation_degrees.y = 0.0
	_armar()
	_crear_aviso()
	_crear_audio()
	# Esperamos un cuadro para que main.gd ya haya creado al jugador
	await get_tree().process_frame
	jugador = get_parent().get("jugador")


func _process(delta: float) -> void:
	_llenar_audio()
	if aviso == null or jugador == null:
		return
	if conduciendo:
		aviso.visible = true
		var kmh := absf(vel) * 3.6
		var modo := "  PRECISIÓN" if Input.is_physical_key_pressed(KEY_SHIFT) else ""
		aviso.text = "%d km/h  ·  horquillas %.2f m%s\nWASD | mouse ↕ horquillas | W acelera | S frena/atrás | Shift precisión | Espacio freno | R/F horquillas | C cámara | E bajarte" % [roundi(kmh), altura, modo]
	elif _cerca():
		aviso.visible = true
		aviso.text = "[E] subir al montacargas"
	else:
		aviso.visible = false
	if conduciendo:
		_mover_camara(delta)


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
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		tercera = not tercera
		_aplicar_camara()
	# Mientras manejás, el jugador está apagado: acá manejamos mouse y Esc
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := SENS_MOUSE * (0.55 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
		horq_obj = clampf(horq_obj + event.relative.y * 0.0035, 0.0, minf(ALTURA_MAX, altura_tope))


func _physics_process(delta: float) -> void:
	var cargado := _lleva_palet()
	var vel_antes := vel
	var giro_yaw := 0.0
	if conduciendo:
		var gas := 0.0
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			gas += 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			gas -= 1.0
		gas_actual = gas
		var precision := Input.is_physical_key_pressed(KEY_SHIFT)
		var freno_mano := Input.is_physical_key_pressed(KEY_SPACE)
		var tope_ad := VEL_PRECISION if precision else VEL_MAX
		var tope_at := minf(VEL_PRECISION, VEL_ATRAS) if precision else VEL_ATRAS
		var acel := ACEL * (0.72 if cargado else 1.0)

		if freno_mano:
			vel = move_toward(vel, 0.0, FRENO_MANO * delta)
		elif gas > 0.0:
			if vel < -0.05:
				vel = move_toward(vel, 0.0, FRENO * delta)
			else:
				# Pierde empuje cerca de la velocidad máxima, como un motor de verdad
				var empuje := acel * (1.0 - 0.55 * clampf(vel / VEL_MAX, 0.0, 1.0))
				vel = move_toward(vel, tope_ad, maxf(empuje, 2.5 if vel > tope_ad else 0.0) * delta)
		elif gas < 0.0:
			if vel > 0.05:
				vel = move_toward(vel, 0.0, FRENO * delta)
			else:
				vel = move_toward(vel, -tope_at, acel * 0.8 * delta)
		else:
			vel = move_toward(vel, 0.0, RODADO * (1.3 if cargado else 1.0) * delta)

		# Dirección con A / D (al soltar vuelve al centro); la cámara mira al frente
		var lado := 0.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			lado += 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			lado -= 1.0
		if lado != 0.0:
			volante_in = clampf(volante_in + lado * (0.7 if precision else 1.4) * delta, -1.0, 1.0)
		else:
			volante_in = move_toward(volante_in, 0.0, 1.6 * delta)
		t_s = t_s + delta if gas < 0.0 else 0.0
		var objetivo := volante_in * DIR_MAX
		var lim := lerpf(DIR_MAX, DIR_MAX_RAPIDO, clampf(absf(vel) / VEL_MAX, 0.0, 1.0))
		if precision:
			lim = minf(lim, DIR_MAX * 0.8)
		objetivo = clampf(objetivo, -lim, lim)
		direccion = move_toward(direccion, objetivo, DIR_VEL * (0.6 if precision else 1.0) * delta)

		# Horquillas con hidráulica (arranca y para suave)
		var meta_h := 0.0
		if Input.is_physical_key_pressed(KEY_R):
			meta_h = HIDRAULICA
			horq_obj = altura
		elif Input.is_physical_key_pressed(KEY_F):
			meta_h = -HIDRAULICA * 1.25
			horq_obj = altura
		elif absf(horq_obj - altura) > 0.01:
			meta_h = HIDRAULICA * clampf((horq_obj - altura) * 4.0, -1.25, 1.0)
		if precision:
			meta_h *= 0.4
		if cargado and meta_h > 0.0:
			meta_h *= 0.8
		vel_horq = move_toward(vel_horq, meta_h, 2.5 * delta)
		var tope := minf(ALTURA_MAX, altura_tope)
		if altura > tope:
			# Entraste con las horquillas altas a donde el techo es bajo: bajan solas
			altura = move_toward(altura, tope, HIDRAULICA * 1.25 * delta)
			vel_horq = minf(vel_horq, 0.0)
		else:
			altura = clampf(altura + vel_horq * delta, 0.0, tope)
			if altura <= 0.0 or altura >= tope:
				vel_horq = 0.0
		carro.position.y = altura
		if mastil2:
			mastil2.position.y = maxf(0.0, altura - 1.5)
		_ajustar_colision_alta(cargado)
	else:
		vel = move_toward(vel, 0.0, FRENO * delta)
		direccion = move_toward(direccion, 0.0, DIR_VEL * delta)

	# Modelo de bicicleta con dirección trasera: gira alrededor del eje delantero
	giro_yaw = vel * tan(direccion) / EJES * delta
	var pivote := global_transform * Vector3(0.0, 0.0, EJE_DEL)
	var desde_pivote := global_position - pivote
	var corrimiento := desde_pivote.rotated(Vector3.UP, giro_yaw) - desde_pivote
	rotate_y(giro_yaw)

	var adelante := -global_transform.basis.z
	velocity.x = adelante.x * vel + corrimiento.x / delta
	velocity.z = adelante.z * vel + corrimiento.z / delta
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravedad * delta
	var vel_choque := vel
	move_and_slide()
	# Si choca contra algo destruible o empujable, lo rompe o lo empuja y sigue (con menos velocidad)
	var conserva := _golpes(vel_choque)
	if conserva >= 0.0:
		vel = vel_choque * conserva
	else:
		# Si choca contra algo, la velocidad real baja y el montacargas frena (con un golpe)
		var real := get_real_velocity().dot(adelante)
		if absf(real) < absf(vel) - 0.4:
			cabeceo += signf(vel) * 0.05
		vel = real if absf(real) < absf(vel) else vel

	acel_actual = lerpf(acel_actual, (vel - vel_antes) / maxf(delta, 0.0001), 0.15)
	_animar_ruedas(delta)

	if conduciendo and jugador:
		jugador.global_position = global_position + Vector3(0.0, 0.05, 0.0)


# Con las horquillas arriba, la caja de choque llega solo hasta el mástil:
# así podés meter el palet en un rack alto aunque abajo haya otro palet.
var _col_alta := -1
func _ajustar_colision_alta(cargado: bool) -> void:
	var alta := 1 if altura > 0.45 else 0
	var clave := alta * 2 + (1 if cargado else 0)
	if clave == _col_alta:
		return
	_col_alta = clave
	var col: CollisionShape3D = get_child(0)
	var bs := col.shape as BoxShape3D
	var ancho := 1.3 if cargado else 1.1
	if alta == 1:
		bs.size = Vector3(ancho, 1.0, 2.7)
		col.position = Vector3(0.0, 0.5, 0.25)
	elif cargado:
		bs.size = Vector3(1.3, 1.0, 3.65)
		col.position = Vector3(0.0, 0.5, -0.225)
	else:
		bs.size = Vector3(1.1, 1.0, 3.3)
		col.position = Vector3(0.0, 0.5, -0.05)


func _lleva_palet() -> bool:
	if carro == null:
		return false
	for c in carro.get_children():
		if c is PhysicsBody3D:
			return true
	return false


func _animar_ruedas(delta: float) -> void:
	for r in ruedas_tras:
		r.rotation.y = -direccion
	for r in ruedas_giro:
		r.rotation.x -= vel * delta / 0.3
	if volante:
		volante.rotation.y = direccion * 3.0


# Cabina: se inclina al frenar/acelerar, se ladea en las curvas y vibra el motor
func _mover_camara(delta: float) -> void:
	var meta_cab := clampf(-acel_actual * 0.012, -0.06, 0.06)
	cabeceo = lerpf(cabeceo, meta_cab, 4.0 * delta)
	var yaw_rate := vel * tan(direccion) / EJES
	rolido = lerpf(rolido, clampf(-yaw_rate * absf(vel) * 0.012, -0.05, 0.05), 4.0 * delta)
	t_vib += delta
	var vib := 0.0025 + 0.004 * clampf(absf(vel) / VEL_MAX, 0.0, 1.0)
	camara.position = cam_base + Vector3(sin(t_vib * 53.0) * vib * 0.5, sin(t_vib * 71.0) * vib, 0.0)
	# Al frente siempre; en reversa (primera persona) mira para atrás sola
	var atras := t_s > 1.0     # cámara de reversa: solo mientras mantenés la S
	mira_yaw = lerp_angle(mira_yaw, PI if atras and not tercera else 0.0, 4.0 * delta)
	# Con las horquillas arriba la vista sube sola para verlas
	var meta_p := -0.08
	if not atras and altura > 1.0:
		meta_p = clampf(atan2(carro.global_position.y + 0.4 - camara.global_position.y, 2.6), -0.2, 0.95)
	mira_pitch = lerpf(mira_pitch, meta_p, 3.0 * delta)
	camara.rotation = Vector3(mira_pitch + cabeceo, mira_yaw, rolido)
	camara.fov = lerpf(camara.fov, 75.0 + absf(vel) * 1.2, 3.0 * delta)
	if tercera:
		# En tercera persona la vista orbita alrededor del montacargas
		pivote3.rotation = Vector3(mira_pitch - 0.32, 0.0, 0.0)
		brazo3.clear_excluded_objects()
		brazo3.add_excluded_object(get_rid())
		for c in carro.get_children():
			if c is CollisionObject3D:
				brazo3.add_excluded_object(c.get_rid())
		camara3.fov = lerpf(camara3.fov, 70.0 + absf(vel) * 1.5, 3.0 * delta)


func _aplicar_camara() -> void:
	if not conduciendo:
		conductor.visible = false
		return
	conductor.visible = tercera
	if tercera:
		mira_pitch = clampf(mira_pitch, deg_to_rad(-40.0), deg_to_rad(35.0))
		camara3.current = true
	else:
		camara.current = true


# Avisa al sistema de destrucción de todo lo que tocamos este cuadro.
# Devuelve qué fracción de la velocidad se conserva, o -1.0 si no hubo nada que romper/empujar.
func _golpes(v_antes: float) -> float:
	# Frenado contra algo pero apretando el acelerador: cuenta como empuje sostenido
	if absf(v_antes) < 0.8:
		if not conduciendo or absf(gas_actual) < 0.5:
			return -1.0
		v_antes = signf(gas_actual) * 1.2
	var d := get_parent().get_node_or_null("Destruccion")
	if d == null:
		return -1.0
	var vv := -global_transform.basis.z * v_antes
	var mejor := -1.0
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var obj := c.get_collider() as Node
		if obj == null:
			continue
		var k: float = d.golpe(obj, vv, c.get_position())
		if k >= 0.0:
			mejor = k if mejor < 0.0 else minf(mejor, k)
	return mejor


func _cerca() -> bool:
	return jugador.global_position.distance_to(global_position) < 2.6


func _subir() -> void:
	conduciendo = true
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	jugador.collision_layer = 0
	jugador.collision_mask = 0
	mira_yaw = 0.0
	mira_pitch = 0.0
	horq_obj = altura
	camara.rotation = Vector3.ZERO
	camara.current = true
	_aplicar_camara()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if audio and not audio.playing:
		audio.play()
		audio_pb = audio.get_stream_playback() as AudioStreamGeneratorPlayback


func _bajar() -> void:
	conduciendo = false
	vel = 0.0
	vel_horq = 0.0
	_aplicar_camara()
	if audio:
		audio.stop()
		audio_pb = null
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


# ---------- Sonido ----------

func _crear_audio() -> void:
	audio = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 11025.0
	gen.buffer_length = 0.12
	audio.stream = gen
	audio.volume_db = -9.0
	# En la web el modo "sample" no reproduce sonido generado: forzamos stream
	audio.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(audio)


func _llenar_audio() -> void:
	if audio_pb == null:
		return
	var n := audio_pb.get_frames_available()
	if n <= 0:
		return
	var sr := 11025.0
	var carga := clampf(absf(acel_actual) / 2.0, 0.0, 1.0)
	var meta_rpm := 0.15 + 0.6 * absf(vel) / VEL_MAX + 0.25 * carga + (0.15 if absf(vel_horq) > 0.05 else 0.0)
	rpm = lerpf(rpm, meta_rpm, 0.08)
	var f := 34.0 + rpm * 70.0
	var amp := 0.10 + 0.10 * rpm
	var bip := vel < -0.05
	var buf := PackedVector2Array()
	buf.resize(n)
	var paso1 := f / sr
	var paso2 := f * 2.01 / sr
	for i in n:
		fase_motor = fmod(fase_motor + paso1, 1.0)
		fase_motor2 = fmod(fase_motor2 + paso2, 1.0)
		var m := (sin(fase_motor * TAU) * 0.6 + sin(fase_motor2 * TAU) * 0.25 + (randf() - 0.5) * 0.12) * amp
		if bip:
			t_bip += 1.0 / sr
			if fmod(t_bip, 0.9) < 0.45:
				fase_bip = fmod(fase_bip + 1100.0 / sr, 1.0)
				m += (0.07 if fase_bip < 0.5 else -0.07)
		else:
			t_bip = 0.0
		buf[i] = Vector2(m, m)
	audio_pb.push_buffer(buf)


# ---------- Armado del modelo ----------

func _mat(color: Color, rugosidad := 0.8) -> StandardMaterial3D:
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
	return mi


func _rueda(padre: Node3D, radio: float) -> Node3D:
	var eje := Node3D.new()
	padre.add_child(eje)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radio
	cm.bottom_radius = radio
	cm.height = 0.22
	mi.mesh = cm
	mi.material_override = mat_negro
	mi.rotation_degrees = Vector3(0, 0, 90)
	eje.add_child(mi)
	# Llanta clara para que se vea girar
	var ll := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.23, radio * 1.1, 0.08)
	ll.mesh = bm
	ll.material_override = mat_acero
	eje.add_child(ll)
	return eje


func _cilindro(pos: Vector3, radio: float, alto: float, mat: Material, rot: Vector3) -> MeshInstance3D:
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
	return mi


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
	var aro := _cilindro(Vector3(0, 1.32, -0.1), 0.14, 0.03, mat_negro, Vector3(-30, 0, 0)) # volante
	volante = Node3D.new()
	volante.position.y = 0.02
	aro.add_child(volante)
	_caja(volante, Vector3.ZERO, Vector3(0.26, 0.03, 0.035), mat_gris)   # rayo, para ver cómo gira
	_caja(volante, Vector3(0.11, 0.03, 0), Vector3(0.03, 0.05, 0.03), mat_naranja)   # perilla

	# Techo de protección
	for sx in [-0.5, 0.5]:
		_caja(self, Vector3(sx, 1.5, -0.5), Vector3(0.05, 1.2, 0.05), mat_gris)
		_caja(self, Vector3(sx, 1.5, 0.95), Vector3(0.05, 1.2, 0.05), mat_gris)
	# Techo de rejilla (antes era una chapa negra que no dejaba ver para arriba)
	for i in 7:
		_caja(self, Vector3(-0.54 + 0.18 * i, 2.1, 0.225), Vector3(0.03, 0.04, 1.6), mat_gris)
	for sz in [-0.5, 0.95]:
		_caja(self, Vector3(0, 2.1, sz), Vector3(1.2, 0.05, 0.05), mat_gris)
	var vidrio := _mat(Color(0.7, 0.85, 0.95), 0.1)
	vidrio.albedo_color.a = 0.15
	vidrio.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_caja(self, Vector3(0, 2.11, 0.225), Vector3(1.18, 0.01, 1.5), vidrio)

	# Ruedas
	# Delanteras fijas (tracción), traseras doblan (dirección)
	for sx in [-1.0, 1.0]:
		var rd := Node3D.new()
		rd.position = Vector3(sx * 0.52, 0.32, -0.25)
		add_child(rd)
		ruedas_giro.append(_rueda(rd, 0.32))
		var tras := Node3D.new()
		tras.position = Vector3(sx * 0.48, 0.26, 1.0)
		add_child(tras)
		ruedas_tras.append(tras)
		ruedas_giro.append(_rueda(tras, 0.26))

	# Mástil
	for sx in [-0.32, 0.32]:
		_caja(self, Vector3(sx, 1.2, -0.95), Vector3(0.08, 2.4, 0.1), mat_gris)
	_caja(self, Vector3(0, 2.4, -0.95), Vector3(0.72, 0.08, 0.1), mat_gris)
	# Mástil interior: sube cuando las horquillas pasan 1,5 m
	mastil2 = Node3D.new()
	add_child(mastil2)
	for sx in [-0.25, 0.25]:
		_caja(mastil2, Vector3(sx, 1.25, -0.99), Vector3(0.07, 2.3, 0.08), mat_acero)
	_caja(mastil2, Vector3(0, 2.38, -0.99), Vector3(0.58, 0.07, 0.08), mat_acero)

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
	camara.position = cam_base
	camara.fov = 75.0
	add_child(camara)

	# Rig de tercera persona
	pivote3 = Node3D.new()
	pivote3.position = Vector3(0, 1.7, 0.35)
	add_child(pivote3)
	brazo3 = SpringArm3D.new()
	brazo3.spring_length = DIST_TERCERA
	brazo3.margin = 0.25
	brazo3.collision_mask = 1
	var esfera := SphereShape3D.new()
	esfera.radius = 0.25
	brazo3.shape = esfera
	pivote3.add_child(brazo3)
	camara3 = Camera3D.new()
	camara3.fov = 70.0
	brazo3.add_child(camara3)
	_armar_conductor()

	# Letras
	_cartel("HANGCHA", Vector3(0, 0.7, 1.62), 0.0, Color(0.95, 0.5, 0.1))
	_cartel("HANGCHA", Vector3(0.56, 0.6, 0.35), 90.0, Color(0.1, 0.1, 0.1))
	_cartel("HANGCHA", Vector3(-0.56, 0.6, 0.35), -90.0, Color(0.1, 0.1, 0.1))


# Operario sentado (solo se ve en tercera persona)
func _armar_conductor() -> void:
	conductor = Node3D.new()
	conductor.visible = false
	add_child(conductor)
	var ropa := _mat(Color(0.12, 0.16, 0.26), 0.9)
	var chaleco := _mat(Color(0.85, 0.9, 0.1), 0.6)
	var piel := _mat(Color(0.78, 0.6, 0.48), 0.8)
	var casco := _mat(Color(0.95, 0.95, 0.92), 0.4)
	_caja(conductor, Vector3(0, 1.32, 0.55), Vector3(0.42, 0.55, 0.26), ropa)        # torso
	_caja(conductor, Vector3(0, 1.36, 0.55), Vector3(0.44, 0.4, 0.28), chaleco)      # chaleco
	_caja(conductor, Vector3(0, 1.72, 0.52), Vector3(0.2, 0.24, 0.22), piel)          # cabeza
	_caja(conductor, Vector3(0, 1.87, 0.52), Vector3(0.25, 0.08, 0.27), casco)        # casco
	for sx in [-0.12, 0.12]:
		_caja(conductor, Vector3(sx, 1.05, 0.3), Vector3(0.15, 0.14, 0.45), ropa)     # muslos
		_caja(conductor, Vector3(sx, 0.8, 0.08), Vector3(0.13, 0.45, 0.13), ropa)     # piernas
	for sx in [-0.26, 0.26]:
		var brazo := _caja(conductor, Vector3(sx * 0.8, 1.38, 0.22), Vector3(0.1, 0.1, 0.48), ropa)
		brazo.rotation_degrees.x = 18.0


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
