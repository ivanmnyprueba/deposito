extends CharacterBody3D
# Retráctil (tipo Jungheinrich ETV): el autoelevador de adentro del depósito.
# Chico, eléctrico y ágil. La rueda de tracción de atrás dobla hasta 90°, así
# que gira sobre el eje de las ruedas de carga (las de las patas).
#
# Dos modos, como se maneja un retráctil de verdad:
#   TRASLADO (al subir): mirás para el lado contrario a las uñas, que van
#     atrás, así el palet no te tapa la vista. W va hacia donde mirás.
#   CARGA: mirás las uñas; W va hacia las uñas para meterte en el rack.
#   Tab             el operario se da vuelta y cambia de modo, en cualquier
#                   momento (el equipo no gira)
#
# Controles (siempre relativos a donde mirás):
#   Láser en las uñas: rojo sin objetivo, amarillo alineado a otra altura, verde listo.
#   Imán: mirando las uñas, si te acercás más o menos derecho, se endereza y centra solo.
#   W / S           acelerar / frenar (parado, S va marcha atrás)
#   A / D           volante; parado y sin W/S gira sobre su propio eje
#   Mantener S      después de 1 s la cámara mira para atrás
#   Mouse ↕         uñas: mouse hacia ABAJO suben, hacia ARRIBA bajan (también R / F)
#   Clic izq / der  inclinar el mástil hacia adelante / hacia atrás
#   Rueda           retráctil: el mástil avanza o vuelve sobre las patas
#   Shift precisión · Espacio freno · C cámara · E subir / bajarte
#
# Palets: no hay tecla para agarrar. Entrás con las uñas en los huecos del
# palet (a la altura justa y derecho). Con las uñas adentro el volante se
# traba y el equipo se centra solo; subís con el mouse y el palet queda
# arriba. Para dejarlo, lo apoyás bajando las uñas y salís marcha atrás.

const VEL_MAX := 3.4           # ~12 km/h
const VEL_ATRAS := 2.2
const ACEL := 2.4
const FRENO := 4.8
const FRENO_MANO := 8.0
const RODADO := 1.4
const VEL_PRECISION := 0.8
const L_RUEDAS := 1.6          # de las ruedas de carga (pivote) a la rueda de tracción
const DIR_MAX := deg_to_rad(90.0)
const DIR_MAX_RAPIDO := deg_to_rad(28.0)
const DIR_VEL := 3.2
const SENS_VOLANTE := 0.0045
const SENS_UNAS := 0.0035
const ALTURA_MAX := 7.0
const HIDRAULICA := 0.55
const REACH_VEL := 0.4
const MAST_ATRAS := 0.95       # z del mástil retraído
const MAST_ADELANTE := -0.1    # z del mástil adelantado
const LARGO_UNA := 1.1
const INCL_MIN := deg_to_rad(-3.0)
const INCL_MAX := deg_to_rad(6.0)

var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var jugador: CharacterBody3D
var conduciendo := false
var vel := 0.0
var direccion := 0.0          # ángulo de la rueda de tracción
var volante_in := 0.0         # -1..1 lo que pide el mouse
var altura := 0.0
var altura_obj := 0.0
var altura_tope := 2.4        # Nave.gd lo sube adentro de la nave
var reach := 0.0              # 0 = retraído, 1 = adelante
var reach_obj := 0.0
var incl := 0.0
var acel_actual := 0.0
var t_s := 0.0                # cuánto hace que mantenés la S
var modo_carga := false       # false = traslado (uñas atrás), true = carga (mirás las uñas)
var giro_auto := 0.0          # lo que falta del giro de 180° con Tab (rad)
var giro_hecho := 0.0
var base_vieja := 0.0         # hacia dónde miraba la cámara antes del giro
var pivot := 0.0              # velocidad de giro sobre el eje (rad/s)
const PIVOT_VEL := 0.9
const GIRO_AUTO_VEL := 1.8

var mastil: Node3D            # se mueve con el retráctil
var mastil2: Node3D
var mastil3: Node3D
var carro: Node3D             # tablero porta-uñas (sube y se inclina)
var rueda_tr: Node3D
var camara: Camera3D
var cam_yaw := 0.0
var cam_pitch := -0.15
var tercera := false
var pivote3: Node3D
var brazo3: SpringArm3D
var camara3: Camera3D
var conductor: Node3D
var aviso: Label
var col_mastil: CollisionShape3D
var col_carga: CollisionShape3D
var laser: MeshInstance3D
var mat_laser: StandardMaterial3D
var iman := {}                # objetivo del imán: {"tipo","p" o "code", "ok_altura"}
const IMAN_DIST := 3.0
const IMAN_ANG := deg_to_rad(25.0)
const IMAN_LAT := 0.55

# Palet
var palet: StaticBody3D = null       # el que llevás arriba de las uñas
var dentro: StaticBody3D = null      # uñas metidas en este palet (sin levantar)
var info := {}                       # última evaluación de uñas vs palet
var t_aviso := 0.0
var balanceo := 0.0
var rearmar := false                 # recién apoyado: hay que bajar las uñas antes de volver a levantar

# Sonido
var audio: AudioStreamPlayer
var audio_pb: AudioStreamGeneratorPlayback
var fase := 0.0
var fase2 := 0.0
var fase_bip := 0.0
var t_bip := 0.0
var bomba := 0.0


func _ready() -> void:
	position = Vector3(-1.55, 0.05, -20.0)
	_armar()
	_crear_aviso()
	_crear_audio()
	await get_tree().process_frame
	jugador = get_parent().get("jugador")


func _process(delta: float) -> void:
	_llenar_audio()
	t_aviso = maxf(0.0, t_aviso - delta)
	if aviso == null or jugador == null:
		return
	if conduciendo:
		aviso.visible = true
		var estado := ""
		if palet:
			estado = "  ·  CARGADO"
			# Física: si el palet va en la punta, al meterlo hasta el tope queda
			# muy adentro del rack y se cae (fisica/PaletTemporal.gd)
			if palet.position.z < -0.75:
				estado += " (¡en la punta de las uñas!)"
		elif dentro:
			estado = "  ·  UÑAS ADENTRO: subí con el mouse"
		aviso.text = ("CARGA (mirás las uñas)" if modo_carga else "TRASLADO (uñas atrás)") + "  ·  %d km/h  ·  uñas %.2f m  ·  incl %+.0f°  ·  retráctil %d cm  ·  rueda %+.0f°%s\nWASD · Tab darte vuelta · mouse ↕ uñas · clic izq/der inclinar · rueda retráctil · Shift · Espacio · C · E" % [
			roundi(absf(vel) * 3.6), altura, rad_to_deg(incl), roundi(reach * (MAST_ATRAS - MAST_ADELANTE) * 100.0), rad_to_deg(direccion), estado]
		_mover_camara(delta)
		_actualizar_laser()
	elif _cerca():
		aviso.visible = true
		aviso.text = "[E] subir al retráctil"
	else:
		aviso.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if jugador == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if conduciendo:
			_bajar()
			get_viewport().set_input_as_handled()
		elif _cerca():
			_subir()
			get_viewport().set_input_as_handled()
		return
	if not conduciendo:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		_pedir_giro()
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		tercera = not tercera
		_aplicar_camara()
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			reach_obj = clampf(reach_obj + 0.25, 0.0, 1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			reach_obj = clampf(reach_obj - 0.25, 0.0, 1.0)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var fino := 0.45 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
		altura_obj = clampf(altura_obj + event.relative.y * SENS_UNAS * fino, 0.0, minf(ALTURA_MAX, altura_tope))


# ======================================================================
#  Física
# ======================================================================

func _physics_process(delta: float) -> void:
	var antes := global_transform
	var vel_antes := vel
	var cargado := palet != null
	if conduciendo:
		_entradas(delta, cargado)
	else:
		vel = move_toward(vel, 0.0, FRENO * delta)
	_hidraulica(delta)
	_palet_logica(delta)

	# Rueda de tracción atrás, pivote en las ruedas de carga (z = 0)
	var giro := vel * sin(direccion) / L_RUEDAS * delta
	var avance := vel * cos(direccion)
	rotate_y(giro)
	_girar_en_eje(delta)
	var adelante := -global_transform.basis.z
	velocity.x = adelante.x * avance
	velocity.z = adelante.z * avance
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravedad * delta
	move_and_slide()
	var real := get_real_velocity().dot(adelante)
	if absf(real) < absf(avance) - 0.3 and absf(cos(direccion)) > 0.3:
		vel = real / maxf(cos(direccion), 0.3)

	# Uñas contra el palet: si chocan, volvemos atrás
	if _chocan_unas():
		global_transform = antes
		vel = 0.0
	elif dentro:
		_centrar(delta)
	elif conduciendo:
		_iman(delta)

	acel_actual = lerpf(acel_actual, (vel - vel_antes) / maxf(delta, 0.0001), 0.15)
	_animar(delta)
	if conduciendo and jugador:
		jugador.global_position = global_position + Vector3(0.0, 0.05, 0.0)


func _signo() -> float:
	return 1.0 if modo_carga else -1.0


func _entradas(delta: float, cargado: bool) -> void:
	var gas := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		gas += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		gas -= 1.0
	if giro_auto > 0.0:
		gas = 0.0
	# Todo se calcula "hacia donde mirás": en traslado eso es hacia atrás del equipo
	var sg := _signo()
	vel *= sg
	var precision := Input.is_physical_key_pressed(KEY_SHIFT)
	var peso := 1.0
	if cargado:
		peso = 0.65 if altura < 1.5 else 0.45
	var tope_ad := VEL_PRECISION if precision or dentro else VEL_MAX
	if cargado and altura > 1.5:
		tope_ad = minf(tope_ad, 1.0)    # con la carga arriba, despacito
	var tope_at := VEL_PRECISION if precision or dentro else VEL_ATRAS
	if Input.is_physical_key_pressed(KEY_SPACE):
		vel = move_toward(vel, 0.0, FRENO_MANO * peso * delta)
	elif gas > 0.0:
		if vel < -0.05:
			vel = move_toward(vel, 0.0, FRENO * peso * delta)
		else:
			vel = move_toward(vel, tope_ad, ACEL * peso * (1.0 - 0.5 * clampf(vel / VEL_MAX, 0.0, 1.0)) * delta)
	elif gas < 0.0:
		if vel > 0.05:
			vel = move_toward(vel, 0.0, FRENO * peso * delta)
		else:
			vel = move_toward(vel, -tope_at, ACEL * 0.8 * peso * delta)
	else:
		vel = move_toward(vel, 0.0, RODADO * delta)
	vel *= sg

	# Volante con A / D (al soltar vuelve al centro). Con las uñas adentro, trabado.
	var lado := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		lado += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		lado -= 1.0
	if giro_auto > 0.0:
		lado = 0.0
	# Parado, sin W ni S: A / D lo hacen girar sobre su propio eje
	if giro_auto > 0.0:
		_entradas_unas(delta)
		return
	var quieto := gas == 0.0 and absf(vel) < 0.15 and dentro == null
	if quieto and lado != 0.0:
		var tope_p := PIVOT_VEL * (0.45 if precision else 1.0) * (0.6 if cargado and altura > 1.5 else 1.0)
		pivot = move_toward(pivot, lado * tope_p, 2.5 * delta)
		vel = move_toward(vel, 0.0, FRENO * delta)
		direccion = move_toward(direccion, signf(lado) * sg * DIR_MAX, DIR_VEL * delta)
		volante_in = 0.0
		t_s = 0.0
		_entradas_unas(delta)
		return
	pivot = move_toward(pivot, 0.0, 4.0 * delta)
	lado *= sg     # en traslado la rueda que dobla queda adelante tuyo
	if dentro:
		volante_in = move_toward(volante_in, 0.0, 2.5 * delta)
	elif lado != 0.0:
		volante_in = clampf(volante_in + lado * (0.8 if precision else 1.6) * delta, -1.0, 1.0)
	else:
		volante_in = move_toward(volante_in, 0.0, 1.8 * delta)
	var s_sola := gas < 0.0
	t_s = t_s + delta if s_sola else 0.0
	var lim := lerpf(DIR_MAX, DIR_MAX_RAPIDO, clampf(absf(vel) / VEL_MAX, 0.0, 1.0))
	var objetivo := clampf(volante_in * DIR_MAX, -lim, lim)
	direccion = move_toward(direccion, objetivo, DIR_VEL * delta)
	_entradas_unas(delta)


func _entradas_unas(delta: float) -> void:
	# Uñas con teclado (además del mouse)
	if Input.is_physical_key_pressed(KEY_R):
		altura_obj = minf(altura_obj + HIDRAULICA * delta, minf(ALTURA_MAX, altura_tope))
	if Input.is_physical_key_pressed(KEY_F):
		altura_obj = maxf(altura_obj - HIDRAULICA * delta, 0.0)
	# Inclinación con los clics
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		incl = maxf(incl - deg_to_rad(5.0) * delta, INCL_MIN)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		incl = minf(incl + deg_to_rad(5.0) * delta, INCL_MAX)


func _hidraulica(delta: float) -> void:
	var tope := minf(ALTURA_MAX, altura_tope)
	altura_obj = minf(altura_obj, tope)
	var v := HIDRAULICA * (0.7 if palet else 1.0)
	if Input.is_physical_key_pressed(KEY_SHIFT):
		v *= 0.4
	var prev := altura
	altura = move_toward(altura, altura_obj, v * delta)
	if altura > tope:
		altura = move_toward(altura, tope, HIDRAULICA * delta)
	bomba = lerpf(bomba, 1.0 if absf(altura - prev) > 0.0005 else 0.0, 0.2)
	reach = move_toward(reach, reach_obj, REACH_VEL * delta)
	_aplicar_mastil()


func _aplicar_mastil() -> void:
	mastil.position.z = lerpf(MAST_ATRAS, MAST_ADELANTE, reach)
	carro.position.y = altura
	carro.rotation.x = incl
	mastil2.position.y = clampf(altura - 0.6, 0.0, 2.2)
	mastil3.position.y = maxf(0.0, altura - 2.8)
	col_mastil.position = Vector3(0.0, 1.2, mastil.position.z)


# ======================================================================
#  Uñas y palets
# ======================================================================

# Mira el palet que tenés adelante y cómo están las uñas respecto de él
func _evaluar(p: Node3D) -> Dictionary:
	var inv := p.global_transform.affine_inverse()
	var raiz := inv * carro.to_global(Vector3(0.0, 0.025, -0.02))
	var punta := inv * carro.to_global(Vector3(0.0, 0.025, -LARGO_UNA))
	var dir := punta - raiz
	var lado := 1.0 if raiz.z > 0.0 else -1.0
	var r := {"p": p, "lado": lado}
	r["alineado"] = absf(dir.normalized().x) < 0.2
	r["lateral"] = (raiz.x + punta.x) / 2.0
	r["prof"] = 0.5 - punta.z * lado          # cuánto pasaron las puntas la cara del palet
	r["y"] = punta.y                            # altura de la uña respecto de la base del palet
	r["y_raiz"] = raiz.y
	var alto := float(p.get_meta("alto", 1.0))
	r["en_hueco"] = r["alineado"] and absf(r["lateral"]) < 0.1 and minf(punta.y, raiz.y) - 0.025 >= -0.04 and maxf(punta.y, raiz.y) + 0.025 <= 0.115
	r["toca"] = r["prof"] > 0.0 and absf(r["lateral"]) < 0.62 and punta.y + 0.025 > 0.0 and punta.y - 0.025 < alto
	return r


func _palet_cerca() -> StaticBody3D:
	var tip := carro.to_global(Vector3(0.0, 0.0, -LARGO_UNA))
	var mejor: StaticBody3D = null
	var mejor_d := 2.0
	for p in get_tree().get_nodes_in_group("palets"):
		if not (p is StaticBody3D) or p == palet:
			continue
		var d: float = (p as Node3D).global_position.distance_to(tip)
		if d < mejor_d:
			mejor_d = d
			mejor = p
	return mejor


func _chocan_unas() -> bool:
	if palet:
		return false
	var p := dentro if dentro else _palet_cerca()
	if p == null:
		info = {}
		return false
	info = _evaluar(p)
	if not info["toca"]:
		if dentro and info["prof"] <= 0.0:
			dentro = null      # sacaste las uñas
		return false
	if info["en_hueco"]:
		if info["prof"] > 1.02:
			return true        # el talón de las uñas topa el palet
		if dentro == null and p.get_parent() == get_parent():
			dentro = p
		return false
	if vel < -0.01:
		return false           # marcha atrás siempre podés salir
	if t_aviso <= 0.0:
		t_aviso = 3.0
		var msg := "Las uñas chocan el palet: "
		if not info["alineado"]:
			msg += "entrá derecho"
		elif absf(info["lateral"]) >= 0.1:
			msg += "centrate con los huecos"
		elif info["y"] > 0.05:
			msg += "bajá un poco las uñas"
		else:
			msg += "subí un poco las uñas"
		_avisar(msg)
	return true


# Con las uñas adentro el equipo se acomoda derecho y centrado
func _centrar(delta: float) -> void:
	if dentro == null or info.is_empty() or absf(vel) < 0.02:
		return
	var p := dentro
	var quiero: Vector3 = -p.global_transform.basis.z * float(info["lado"])
	quiero.y = 0.0
	var tengo := -global_transform.basis.z
	tengo.y = 0.0
	var ang := atan2(tengo.cross(quiero).y, tengo.dot(quiero))
	rotate_y(clampf(ang, -0.35 * delta, 0.35 * delta))
	var corr := p.global_transform.basis.x * -float(info["lateral"])
	corr.y = 0.0
	global_position += corr.limit_length(0.25 * delta)


func _palet_logica(_delta: float) -> void:
	if palet:
		if not is_instance_valid(palet):
			_soltar_col()
			palet = null
			return
		# ¿Se apoyó en algo? (piso, rack, camión, otro palet). Varios rayos: en
		# el rack el palet se apoya en los largueros, no en el medio.
		var y_apoyo := _apoyo_y(palet)
		if y_apoyo > -INF and palet.global_position.y <= y_apoyo + 0.004 and altura_obj < altura + 0.001:
			_apoyar_palet(y_apoyo)
		_ajustar_col_carga()
		return
	if dentro == null or info.is_empty():
		return
	if not is_instance_valid(dentro):
		dentro = null
		return
	# Las uñas tocan el piso del palet por abajo: si están bien metidas, lo levantan
	var y_top: float = maxf(info["y"], info["y_raiz"]) + 0.025
	if rearmar:
		if y_top < 0.095:
			rearmar = false
	elif y_top >= 0.11:
		if info["prof"] >= 0.6:
			_levantar(dentro)
		else:
			altura = maxf(0.0, altura - (y_top - 0.11))
			altura_obj = minf(altura_obj, altura)
			carro.position.y = altura
			if t_aviso <= 0.0:
				t_aviso = 3.0
				_avisar("Metele las uñas hasta el fondo antes de levantar")
	# Y no pueden bajar más que la base del palet (si está en un rack)
	var y_bot: float = minf(info["y"], info["y_raiz"]) - 0.025
	if y_bot < -0.04 and dentro.global_position.y > 0.05:
		altura += (-0.04 - y_bot)
		altura_obj = maxf(altura_obj, altura)
		carro.position.y = altura


# Altura donde se apoya el palet (toda la huella: en el rack, los largueros), o -INF
func _apoyo_y(p: Node3D) -> float:
	return Fisica.apoyo_palet(p, [p.get_rid(), get_rid()])


func _levantar(p: StaticBody3D) -> void:
	dentro = null
	palet = p
	var tr := carro.global_transform.affine_inverse() * p.global_transform
	var giro := 0.0 if absf(wrapf(tr.basis.get_euler().y, -PI, PI)) < PI / 2.0 else PI
	p.collision_layer = 0
	add_collision_exception_with(p)
	p.reparent(carro)
	p.position = Vector3(0.0, -0.06, tr.origin.z)
	p.rotation = Vector3(0.0, giro, 0.0)
	_ajustar_col_carga()


func _apoyar_palet(y: float) -> void:
	var p := palet
	palet = null
	p.reparent(get_parent())
	p.global_position.y = y
	var r := p.global_rotation
	p.global_rotation = Vector3(0.0, r.y, 0.0)
	p.collision_layer = 1
	remove_collision_exception_with(p)
	_soltar_col()
	dentro = p
	rearmar = true
	info = _evaluar(p)
	# Física: si quedó en altura, al sacar las uñas se prueba si está bien apoyado
	Fisica.palet_apoyado(p, self)


func _ajustar_col_carga() -> void:
	if palet == null:
		return
	var alto := float(palet.get_meta("alto", 1.0))
	var bs := col_carga.shape as BoxShape3D
	bs.size = Vector3(1.18, maxf(0.2, alto - 0.08), 0.98)
	var tf := global_transform.affine_inverse() * palet.global_transform
	col_carga.transform = Transform3D(tf.basis, tf.origin + tf.basis.y * (0.08 + bs.size.y / 2.0))
	col_carga.disabled = false


func _soltar_col() -> void:
	col_carga.disabled = true


func _avisar(t: String) -> void:
	var tareas := get_parent().get_node_or_null("Tareas")
	if tareas and tareas.has_method("_toast"):
		tareas.call("_toast", t, Color(0.95, 0.65, 0.3))


# ======================================================================
#  Cámara, animación, subir / bajar
# ======================================================================

func _mover_camara(delta: float) -> void:
	var atras := t_s > 1.0     # cámara de reversa: solo mientras mantenés la S
	var base := 0.0 if modo_carga else PI
	if giro_auto > 0.0:
		# durante el giro de 180° la vista queda quieta y el equipo gira debajo
		cam_yaw = base_vieja - giro_hecho
	else:
		var meta_yaw := base + (PI if atras and not tercera else 0.0)
		cam_yaw = lerp_angle(cam_yaw, meta_yaw, 4.0 * delta)
	# Mira solo hacia las uñas cuando las subís (si las estás mirando)
	var mira_unas := modo_carga != atras
	var meta_pitch := -0.18
	if mira_unas and altura > 1.0:
		var ojo := camara.global_position.y
		var unas := carro.global_position.y + 0.4
		meta_pitch = clampf(atan2(unas - ojo, 2.4), -0.3, 1.05)
	cam_pitch = lerpf(cam_pitch, meta_pitch, 3.0 * delta)
	var cab := clampf(-acel_actual * 0.01, -0.05, 0.05)
	camara.rotation = Vector3(cam_pitch + cab, cam_yaw, balanceo * 0.3)
	_camara_sin_atravesar()
	camara.fov = lerpf(camara.fov, 74.0 + absf(vel) * 1.5, 3.0 * delta)
	if tercera:
		pivote3.rotation = Vector3(-0.38 + cam_pitch * 0.5, cam_yaw, 0.0)
		brazo3.clear_excluded_objects()
		brazo3.add_excluded_object(get_rid())
		if palet:
			brazo3.add_excluded_object(palet.get_rid())
		# tampoco en tercera persona: acorto el brazo si la cámara caería en un rack
		var dir3 := brazo3.global_transform.basis.z
		var largo := 4.6
		while largo > 1.0 and not _fuera_de_racks(brazo3.global_position + dir3 * largo):
			largo -= 0.2
		brazo3.spring_length = lerpf(brazo3.spring_length, largo, 0.3)


# ----------------------------------------------------------------------
#  Giro sobre el eje (A/D parado) y giro de 180° con Tab
# ----------------------------------------------------------------------

func _pedir_giro() -> void:
	# Tab: el operario se da vuelta (el equipo no gira). Se puede en cualquier momento.
	modo_carga = not modo_carga
	t_s = 0.0
	_avisar("Mirás las UÑAS: W va hacia las uñas" if modo_carga else "Mirás al FRENTE: uñas atrás, W hacia donde mirás")


func _girar_en_eje(delta: float) -> void:
	var paso := 0.0
	if giro_auto > 0.0:
		vel = move_toward(vel, 0.0, FRENO_MANO * delta)
		direccion = move_toward(direccion, DIR_MAX, DIR_VEL * delta)
		var v := GIRO_AUTO_VEL * (0.6 if palet and altura > 1.5 else 1.0)
		paso = minf(v * delta, giro_auto)
	elif absf(pivot) > 0.001:
		paso = pivot * delta
	if paso == 0.0:
		return
	var choca_antes := test_move(global_transform, Vector3(0, 0.02, 0))
	var antes := global_transform
	rotate_y(paso)
	var choca := test_move(global_transform, Vector3(0, 0.02, 0)) and not choca_antes
	if choca or _chocan_unas():
		global_transform = antes
		pivot = 0.0
		if giro_auto > 0.0:
			# no entra: vuelve al modo de antes con la vista donde quedó
			modo_carga = not modo_carga
			cam_yaw = base_vieja - giro_hecho
			giro_auto = 0.0
			_avisar("No hay lugar para girar: alejate un poco del rack")
		return
	if giro_auto > 0.0:
		giro_auto -= paso
		giro_hecho += paso
		if giro_auto <= 0.0001:
			giro_auto = 0.0
			cam_yaw = 0.0 if modo_carga else PI
			direccion = 0.0


# ----------------------------------------------------------------------
#  Imán de entrada al rack + láser de las uñas
#  Mirando las uñas, si te acercás más o menos derecho a un palet (uñas
#  vacías) o a un hueco libre del rack (con palet), el equipo se endereza
#  y se centra solo mientras avanzás. Parado no hace nada.
# ----------------------------------------------------------------------

func _buscar_objetivo() -> Dictionary:
	if not modo_carga or dentro:
		return {}
	var adelante := -global_transform.basis.z
	adelante.y = 0.0
	adelante = adelante.normalized()
	var punta := carro.to_global(Vector3(0.0, 0.0, -LARGO_UNA))
	if palet == null:
		var mejor := {}
		var mejor_d := IMAN_DIST
		for p in get_tree().get_nodes_in_group("palets"):
			if not (p is StaticBody3D) or not is_instance_valid(p):
				continue
			var pn := p as Node3D
			var d := pn.global_position - punta
			d.y = 0.0
			var largo := d.dot(adelante)
			if largo < -0.6 or largo > IMAN_DIST:
				continue
			# eje de entrada del palet (su z), del lado que te queda
			var ej := pn.global_transform.basis.z
			ej.y = 0.0
			ej = ej.normalized()
			if ej.dot(adelante) < 0.0:
				ej = -ej
			var ang := absf(adelante.signed_angle_to(ej, Vector3.UP))
			if ang > IMAN_ANG:
				continue
			var lat := (pn.global_position - global_position)
			lat.y = 0.0
			var lat_v := lat - ej * lat.dot(ej)
			if lat_v.length() > IMAN_LAT:
				continue
			if largo < mejor_d:
				mejor_d = largo
				var y_rel := punta.y - pn.global_position.y + 0.025
				mejor = {"tipo": "palet", "nodo": pn, "eje": ej, "centro": pn.global_position,
					"ok": y_rel >= 0.015 and y_rel <= 0.09}
		return mejor
	# Con palet: busco un hueco libre del rack enfrente
	var nave := get_parent().get_node_or_null("Nave")
	if nave == null:
		return {}
	var cp := palet.global_position
	var mejor2 := {}
	var mejor_d2 := IMAN_DIST + 1.2
	for code in nave.slots:
		var sl: Dictionary = nave.slots[code]
		var pos: Vector3 = sl["pos"]
		if absf(pos.y - cp.y) > 2.0 and absf(pos.y - altura) > 2.0:
			continue
		var d2 := pos - cp
		d2.y = 0.0
		var largo2 := d2.dot(adelante)
		if largo2 < -0.3 or largo2 > mejor_d2:
			continue
		var ej2 := Vector3(signf(adelante.x), 0.0, 0.0) if absf(adelante.x) > 0.01 else Vector3.RIGHT
		if absf(adelante.signed_angle_to(ej2, Vector3.UP)) > IMAN_ANG:
			continue
		if absf(d2.z) > IMAN_LAT:
			continue
		if nave.ocupante(code) != null:
			continue
		var base := cp.y - 0.0
		# preferí el nivel más cercano en altura
		var dy := absf(base - pos.y)
		if not mejor2.is_empty() and absf(largo2 - mejor_d2) < 0.3 and dy >= float(mejor2["dy"]):
			continue
		mejor_d2 = largo2
		mejor2 = {"tipo": "hueco", "code": code, "eje": ej2, "centro": pos, "dy": dy,
			"ok": base - pos.y >= 0.02 and base - pos.y <= 0.3}
	return mejor2


func _iman(delta: float) -> void:
	iman = _buscar_objetivo()
	if iman.is_empty() or vel <= 0.02:
		return
	var fuerza := clampf(vel / 0.8, 0.0, 1.0)
	var adelante := -global_transform.basis.z
	adelante.y = 0.0
	var ang := adelante.normalized().signed_angle_to(iman["eje"], Vector3.UP)
	rotate_y(clampf(ang, -0.7 * fuerza * delta, 0.7 * fuerza * delta))
	# centro lateral: el centro de las uñas contra el centro del objetivo
	var ej: Vector3 = iman["eje"]
	var ref := palet.global_position if palet else carro.to_global(Vector3(0, 0, -LARGO_UNA * 0.5))
	var off: Vector3 = iman["centro"] - ref
	off.y = 0.0
	var lat := off - ej * off.dot(ej)
	global_position += lat.limit_length(0.45 * fuerza * delta)
	volante_in = move_toward(volante_in, 0.0, 2.0 * delta)


func _actualizar_laser() -> void:
	if laser == null:
		return
	laser.visible = conduciendo and modo_carga
	if not laser.visible:
		return
	if not conduciendo or dentro:
		iman = {}
	elif vel <= 0.02:
		iman = _buscar_objetivo()
	var c := Color(1.0, 0.15, 0.1)
	if dentro:
		c = Color(0.2, 1.0, 0.3)
	elif not iman.is_empty():
		c = Color(0.2, 1.0, 0.3) if iman["ok"] else Color(1.0, 0.8, 0.1)
	mat_laser.albedo_color = c
	mat_laser.emission = c


# La cámara nunca se mete en un rack: si atrás tuyo hay algo pegado,
# se corre hacia adentro de la cabina y sigue mirando lo mismo.
const CAM_BASE := Vector3(-0.1, 1.75, 1.7)
func _camara_sin_atravesar() -> void:
	var espacio := get_world_3d().direct_space_state
	var mira := -camara.global_transform.basis.z
	mira.y = 0.0
	mira = mira.normalized()
	var centro := to_global(Vector3(-0.1, 1.75, 0.9))
	var deseo := to_global(CAM_BASE)
	var excl := [get_rid()]
	if palet:
		excl.append(palet.get_rid())
	if dentro:
		excl.append(dentro.get_rid())
	# hasta dónde puedo ir desde el centro de la cabina, más un margen hacia donde miro
	var punto := deseo
	var q := PhysicsRayQueryParameters3D.create(centro, deseo)
	q.exclude = excl
	var h := espacio.intersect_ray(q)
	if h:
		punto = (h.position as Vector3) - (deseo - centro).normalized() * 0.2
	var q2 := PhysicsRayQueryParameters3D.create(punto, punto + mira * 0.35)
	q2.exclude = excl
	var h2 := espacio.intersect_ray(q2)
	if h2:
		punto -= mira * (0.35 - punto.distance_to(h2.position))
	# Caras de los racks (los huecos están abiertos y el rayo no los ve)
	if _fuera_de_racks(punto) == false:
		var desde := punto
		for i in range(1, 11):
			var cand := desde.lerp(centro, i / 10.0)
			punto = cand
			if _fuera_de_racks(cand):
				break
	# no más adentro que el centro de la cabina
	var local := to_local(punto)
	local.z = clampf(local.z, 0.3, CAM_BASE.z)
	local.x = clampf(local.x, -0.6, 0.6)
	camara.position = camara.position.lerp(local, 0.5)


var _caras: Array = []   # [cara_x, dir, zmin, zmax] por fila de racks
func _fuera_de_racks(pt: Vector3) -> bool:
	if _caras.is_empty():
		var nave := get_parent().get_node_or_null("Nave")
		if nave == null:
			return true
		var por := {}
		for code in nave.slots:
			var sl: Dictionary = nave.slots[code]
			var k := "%s_%d" % [str(sl["cara"]), nave.dir_de(code)]
			var z: float = (sl["pos"] as Vector3).z
			if not por.has(k):
				por[k] = [float(sl["cara"]), float(nave.dir_de(code)), z, z]
			por[k][2] = minf(por[k][2], z)
			por[k][3] = maxf(por[k][3], z)
		_caras = por.values()
	for c in _caras:
		if pt.z < c[2] - 0.8 or pt.z > c[3] + 0.8:
			continue
		var afuera: float = (pt.x - c[0]) * c[1]    # >0 = del lado del pasillo
		if afuera < 0.22 and afuera > -1.6:
			return false
	return true


func _animar(delta: float) -> void:
	rueda_tr.rotation.y = direccion
	(rueda_tr.get_child(0) as Node3D).rotation.x -= vel * delta / 0.17
	# Con carga arriba, el mástil se hamaca en las curvas y al frenar
	var yaw_rate := vel * sin(direccion) / L_RUEDAS
	var meta := clampf(-yaw_rate * absf(vel) * 0.02 * (1.0 + altura * 0.3) * (1.5 if palet else 0.6), -0.06, 0.06)
	balanceo = lerpf(balanceo, meta, 3.0 * delta)
	mastil.rotation.z = balanceo * 0.4


func _aplicar_camara() -> void:
	conductor.visible = conduciendo and tercera
	if not conduciendo:
		return
	if tercera:
		camara3.current = true
	else:
		camara.current = true


func _cerca() -> bool:
	return jugador.global_position.distance_to(to_global(Vector3(0, 0, 1.4))) < 2.0


func _subir() -> void:
	conduciendo = true
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	jugador.collision_layer = 0
	jugador.collision_mask = 0
	modo_carga = false
	giro_auto = 0.0
	cam_yaw = PI
	camara.current = true
	_aplicar_camara()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if audio and not audio.playing:
		audio.play()
		audio_pb = audio.get_stream_playback() as AudioStreamGeneratorPlayback


func _bajar() -> void:
	conduciendo = false
	vel = 0.0
	pivot = 0.0
	if laser:
		laser.visible = false
	_aplicar_camara()
	if audio:
		audio.stop()
		audio_pb = null
	var lado := global_transform.basis.x * 1.2
	var base := to_global(Vector3(0, 0, 1.5))
	var a := base + lado
	var b := base - lado
	jugador.global_position = (a if absf(a.x - 6.0) < absf(b.x - 6.0) else b) + Vector3(0.0, 0.05, 0.0)
	jugador.rotation.y = rotation.y
	jugador.velocity = Vector3.ZERO
	jugador.collision_layer = 1
	jugador.collision_mask = 1
	jugador.process_mode = Node.PROCESS_MODE_INHERIT
	var cam = jugador.get("camara")
	if cam:
		cam.current = true


# ======================================================================
#  Modelo
# ======================================================================

func _armar() -> void:
	var m_amar := _mat(Color(0.95, 0.75, 0.08), 0.45)     # amarillo Jungheinrich
	var m_gris := _mat(Color(0.22, 0.23, 0.25), 0.6)
	var m_negro := _mat(Color(0.04, 0.04, 0.04), 0.9)
	var m_acero := _mat(Color(0.55, 0.57, 0.60), 0.4)
	var m_vidrio := _mat(Color(0.7, 0.85, 0.95), 0.1)
	m_vidrio.albedo_color.a = 0.18
	m_vidrio.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Colisiones: chasis, mástil (se mueve) y la carga (cuando llevás un palet)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.27, 1.0, 1.25)
	col.shape = bs
	col.position = Vector3(0, 0.5, 1.62)
	add_child(col)
	col_mastil = CollisionShape3D.new()
	var bm := BoxShape3D.new()
	bm.size = Vector3(0.9, 2.2, 0.16)
	col_mastil.shape = bm
	add_child(col_mastil)
	col_carga = CollisionShape3D.new()
	col_carga.shape = BoxShape3D.new()
	col_carga.disabled = true
	add_child(col_carga)

	# Chasis con el compartimento del operario (va sentado de costado)
	_caja(self, Vector3(0, 0.45, 1.62), Vector3(1.27, 0.7, 1.25), m_amar)
	_caja(self, Vector3(0, 0.12, 1.62), Vector3(1.29, 0.22, 1.27), m_gris)
	_caja(self, Vector3(0.38, 1.05, 1.95), Vector3(0.5, 0.5, 0.55), m_amar)      # torre del tablero
	_caja(self, Vector3(-0.2, 0.86, 1.75), Vector3(0.5, 0.1, 0.5), m_negro)      # asiento
	_caja(self, Vector3(-0.2, 1.2, 2.0), Vector3(0.5, 0.55, 0.08), m_negro)      # respaldo
	_caja(self, Vector3(0.38, 1.33, 1.7), Vector3(0.2, 0.06, 0.15), m_negro)     # joystick / mini-volante
	var etiqueta := Label3D.new()
	etiqueta.text = "JUNGHEINRICH"
	etiqueta.font_size = 48
	etiqueta.pixel_size = 0.004
	etiqueta.modulate = Color(0.1, 0.1, 0.1)
	etiqueta.position = Vector3(0.64, 0.55, 1.62)
	etiqueta.rotation_degrees.y = 90.0
	add_child(etiqueta)
	var et2 := etiqueta.duplicate() as Label3D
	et2.position = Vector3(-0.64, 0.55, 1.62)
	et2.rotation_degrees.y = -90.0
	add_child(et2)
	# Techo protector de rejilla: se ve para arriba
	for sx in [-0.6, 0.6]:
		for sz in [1.05, 2.2]:
			_caja(self, Vector3(sx, 1.6, sz), Vector3(0.05, 2.1, 0.05), m_gris)
	for i in 7:
		_caja(self, Vector3(-0.6 + 0.2 * i, 2.63, 1.62), Vector3(0.03, 0.04, 1.2), m_gris)
	for sz in [1.05, 2.2]:
		_caja(self, Vector3(0, 2.63, sz), Vector3(1.25, 0.05, 0.05), m_gris)
	_caja(self, Vector3(0, 2.64, 1.62), Vector3(1.2, 0.01, 1.15), m_vidrio)
	# Patas con las ruedas de carga en la punta (z = 0 es el pivote)
	for sx in [-0.66, 0.66]:
		_caja(self, Vector3(sx, 0.11, 0.5), Vector3(0.13, 0.2, 1.1), m_amar)
		var r := _cilindro(Vector3(sx, 0.1, 0.0), 0.1, 0.1, m_negro)
		r.rotation_degrees.z = 90.0
	# Rueda de tracción (dobla hasta 90°)
	rueda_tr = Node3D.new()
	rueda_tr.position = Vector3(0, 0.17, L_RUEDAS)
	add_child(rueda_tr)
	var rt := Node3D.new()
	rueda_tr.add_child(rt)
	var rueda := _cilindro(Vector3.ZERO, 0.17, 0.14, m_negro)
	rueda.rotation_degrees.z = 90.0
	rueda.reparent(rt)
	# Luz azul de seguridad proyectada adelante en el piso
	var azul := SpotLight3D.new()
	azul.position = Vector3(0, 2.6, 1.0)
	azul.rotation_degrees.x = -70.0
	azul.light_color = Color(0.2, 0.45, 1.0)
	azul.light_energy = 3.0
	azul.spot_range = 6.0
	azul.spot_angle = 8.0
	add_child(azul)

	# Mástil triple (el retráctil lo lleva adelante y atrás sobre las patas)
	mastil = Node3D.new()
	mastil.position = Vector3(0, 0, MAST_ATRAS)
	add_child(mastil)
	for sx in [-0.42, 0.42]:
		_caja(mastil, Vector3(sx, 1.15, 0), Vector3(0.09, 2.2, 0.12), m_gris)
	_caja(mastil, Vector3(0, 2.22, 0), Vector3(0.93, 0.07, 0.12), m_gris)
	_caja(mastil, Vector3(0, 0.12, 0.05), Vector3(0.93, 0.1, 0.2), m_gris)
	mastil2 = Node3D.new()
	mastil.add_child(mastil2)
	for sx in [-0.35, 0.35]:
		_caja(mastil2, Vector3(sx, 1.2, -0.04), Vector3(0.07, 2.2, 0.09), m_acero)
	_caja(mastil2, Vector3(0, 2.27, -0.04), Vector3(0.77, 0.06, 0.09), m_acero)
	mastil3 = Node3D.new()
	mastil2.add_child(mastil3)
	for sx in [-0.28, 0.28]:
		_caja(mastil3, Vector3(sx, 1.25, -0.08), Vector3(0.06, 2.2, 0.08), m_acero)
	_caja(mastil3, Vector3(0, 2.32, -0.08), Vector3(0.62, 0.06, 0.08), m_acero)
	# Tablero porta-uñas
	carro = Node3D.new()
	carro.position = Vector3(0, 0, -0.12)
	mastil.add_child(carro)
	_caja(carro, Vector3(0, 0.45, 0), Vector3(0.95, 0.06, 0.04), m_gris)
	_caja(carro, Vector3(0, 0.1, 0), Vector3(0.95, 0.06, 0.04), m_gris)
	for sx in [-0.3, 0.3]:
		_caja(carro, Vector3(sx, 0.3, 0.01), Vector3(0.11, 0.6, 0.05), m_acero)
		_caja(carro, Vector3(sx, 0.025, -LARGO_UNA / 2.0 - 0.02), Vector3(0.11, 0.05, LARGO_UNA), m_acero)
	_caja(carro, Vector3(0, 0.75, 0.0), Vector3(0.95, 0.5, 0.02), _mat(Color(0.3, 0.3, 0.3), 0.8))   # rejilla de carga
	# Láser: rojo sin objetivo, amarillo alineado pero a otra altura, verde listo para entrar
	mat_laser = StandardMaterial3D.new()
	mat_laser.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_laser.emission_enabled = true
	mat_laser.albedo_color = Color(1, 0.15, 0.1)
	laser = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.012, 0.012, 2.5)
	laser.mesh = lm
	laser.material_override = mat_laser
	laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser.position = Vector3(0, 0.03, -LARGO_UNA - 1.25)
	laser.visible = false
	carro.add_child(laser)

	# Cámara del operario
	camara = Camera3D.new()
	camara.position = Vector3(-0.1, 1.75, 1.7)
	camara.fov = 74.0
	camara.near = 0.03
	add_child(camara)
	pivote3 = Node3D.new()
	pivote3.position = Vector3(0, 1.8, 1.4)
	add_child(pivote3)
	brazo3 = SpringArm3D.new()
	brazo3.spring_length = 4.6
	brazo3.margin = 0.25
	var esfera := SphereShape3D.new()
	esfera.radius = 0.25
	brazo3.shape = esfera
	pivote3.add_child(brazo3)
	camara3 = Camera3D.new()
	camara3.fov = 70.0
	brazo3.add_child(camara3)

	# Operario (solo en tercera persona)
	conductor = Node3D.new()
	conductor.visible = false
	add_child(conductor)
	var ropa := _mat(Color(0.12, 0.16, 0.26), 0.9)
	_caja(conductor, Vector3(-0.2, 1.25, 1.82), Vector3(0.4, 0.55, 0.26), ropa)
	_caja(conductor, Vector3(-0.2, 1.3, 1.82), Vector3(0.42, 0.4, 0.28), _mat(Color(0.85, 0.9, 0.1), 0.6))
	_caja(conductor, Vector3(-0.2, 1.65, 1.8), Vector3(0.2, 0.24, 0.22), _mat(Color(0.78, 0.6, 0.48), 0.8))
	_caja(conductor, Vector3(-0.2, 1.8, 1.8), Vector3(0.25, 0.08, 0.27), _mat(Color(0.95, 0.95, 0.92), 0.4))
	_aplicar_mastil()


func _mat(color: Color, rugosidad: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	return m


func _caja(padre: Node, pos: Vector3, tam: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


func _cilindro(pos: Vector3, radio: float, alto: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radio
	cm.bottom_radius = radio
	cm.height = alto
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _crear_aviso() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 2
	add_child(capa)
	aviso = Label.new()
	aviso.add_theme_font_size_override("font_size", 20)
	aviso.add_theme_color_override("font_color", Color(0.95, 0.8, 0.3))
	aviso.add_theme_color_override("font_outline_color", Color.BLACK)
	aviso.add_theme_constant_override("outline_size", 5)
	aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	aviso.offset_left = -420
	aviso.offset_right = 420
	aviso.offset_top = -170
	aviso.offset_bottom = -120
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso.visible = false
	capa.add_child(aviso)


# ======================================================================
#  Sonido eléctrico: zumbido del motor, bomba hidráulica y bip de reversa
# ======================================================================

func _crear_audio() -> void:
	audio = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 11025.0
	gen.buffer_length = 0.12
	audio.stream = gen
	audio.volume_db = -12.0
	audio.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(audio)


func _llenar_audio() -> void:
	if audio_pb == null:
		return
	var n := audio_pb.get_frames_available()
	if n <= 0:
		return
	var sr := 11025.0
	var f := 160.0 + absf(vel) * 140.0
	var amp := 0.03 + 0.08 * clampf(absf(vel) / VEL_MAX + absf(acel_actual) * 0.1, 0.0, 1.0)
	var bip := vel < -0.05
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		fase = fmod(fase + f / sr, 1.0)
		fase2 = fmod(fase2 + 92.0 / sr, 1.0)
		var s := sin(fase * TAU) * amp
		s += (sin(fase2 * TAU) * 0.5 + randf_range(-0.5, 0.5)) * 0.07 * bomba
		if bip:
			t_bip += 1.0 / sr
			if fmod(t_bip, 0.9) < 0.4:
				fase_bip = fmod(fase_bip + 1450.0 / sr, 1.0)
				s += (0.07 if fase_bip < 0.5 else -0.07)
		buf[i] = Vector2(s, s)
	audio_pb.push_buffer(buf)
