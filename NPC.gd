extends Node3D
# Rutina del operario NPC (el modelo de Blender, character/Untitled.glb).
#
# El modelo viene dividido en piezas sueltas (cabeza, brazos, piernas...).
# Al arrancar las agrupamos en "articulaciones" (cadera, rodilla, hombro,
# codo, cuello) y las movemos por código, así camina con pasos de verdad,
# balancea los brazos y gira la cabeza, sin necesidad de esqueleto.
#
# Rutina (en loop):
#   oficina (en la compu) -> baño (se lava las manos) -> pasillo 1 (cuenta
#   cajas) -> pasillo 2 (cuenta cajas) -> sale a fumar afuera -> vuelve a la
#   oficina. Abre y cierra las puertas solo.
# Si te ve, se frena y se queda mirándote. Después sigue, pero la cabeza te
# sigue mientras estés cerca.

const ESCALA := 0.72            # el modelo mide ~2,4 m en Blender -> ~1,75 m
const VEL_CAMINAR := 1.15       # m/s
const VEL_GIRO := 5.0           # rad/s
const DIST_VER := 7.5           # a qué distancia te puede ver
const DIST_SEGUIR := 6.0        # mientras estés a esta distancia, la cabeza te sigue
const TIEMPO_MIRAR := 4.0       # cuánto se queda frenado mirándote

# Pasos de la rutina. "ir" = caminar hasta el punto. Las acciones tienen
# punto, hacia dónde mira (grados, 0 = +Z) y cuántos segundos dura.
const RUTINA := [
	{"accion": "compu", "pos": Vector2(-9.45, -11.8), "mira": -90.0, "seg": 9.0},
	{"ir": Vector2(-7.0, -12.0)},
	{"ir": Vector2(-5.0, -11.9)},
	{"ir": Vector2(-5.0, -10.3)},
	{"accion": "lavar", "pos": Vector2(-5.0, -7.85), "mira": 0.0, "seg": 6.0},
	{"ir": Vector2(-5.0, -10.3)},
	{"ir": Vector2(-5.0, -11.9)},
	{"ir": Vector2(-5.5, -13.4)},
	{"ir": Vector2(-2.0, -13.4)},
	{"ir": Vector2(0.0, -13.4)},
	{"ir": Vector2(0.0, -5.0)},
	{"accion": "mirar", "pos": Vector2(0.0, -4.0), "mira": 180.0, "seg": 3.0},
	{"ir": Vector2(0.0, -13.4)},
	{"ir": Vector2(1.0, -15.4)},
	{"accion": "contar", "pos": Vector2(1.85, -15.6), "mira": 90.0, "seg": 10.0},
	{"ir": Vector2(1.0, -14.0)},
	{"ir": Vector2(5.6, -13.4)},
	{"ir": Vector2(5.6, -10.4)},
	{"accion": "contar", "pos": Vector2(6.9, -10.4), "mira": 90.0, "seg": 9.0},
	{"ir": Vector2(5.6, -10.4)},
	{"ir": Vector2(5.6, -13.4)},
	{"ir": Vector2(-2.0, -13.4)},
	{"ir": Vector2(-5.5, -13.4)},
	{"ir": Vector2(-8.4, -12.3)},
	{"ir": Vector2(-8.4, -10.3)},
	{"accion": "fumar", "pos": Vector2(-9.9, -9.5), "mira": 20.0, "seg": 14.0},
	{"ir": Vector2(-8.4, -10.3)},
	{"ir": Vector2(-8.4, -12.3)},
]

var main: Node
var cuerpo: Node3D              # todo menos piernas (sube y baja al caminar)
var torso: Node3D
var cabeza: Node3D
var hombro_i: Node3D
var hombro_d: Node3D
var codo_i: Node3D
var codo_d: Node3D
var cadera_i: Node3D
var cadera_d: Node3D
var rodilla_i: Node3D
var rodilla_d: Node3D
var cigarro: Node3D
var brasa: OmniLight3D
var colision: AnimatableBody3D

var paso_idx := 0
var t_accion := 0.0
var fase := 0.0                 # fase del ciclo de caminar
var velocidad_actual := 0.0
var yaw := 0.0
var t_mirar := 0.0              # >0 mientras está frenado mirándote
var enfriamiento_mirar := 0.0   # para no frenar cada medio segundo
var mira_cabeza := Vector2.ZERO # yaw, pitch de la cabeza
var puertas_abiertas: Array = []
var objetivos := {}             # articulación -> rotación deseada
var t := 0.0


func _ready() -> void:
	main = get_parent()
	# Posición inicial: en la oficina, frente a la compu. Pisa el transform de main.tscn.
	var p0: Vector2 = RUTINA[0]["pos"]
	yaw = deg_to_rad(RUTINA[0]["mira"])
	transform = Transform3D(Basis.from_scale(Vector3.ONE * ESCALA), Vector3(p0.x, 0.0, p0.y))
	_armar_esqueleto()
	_armar_cigarro()
	_armar_colision()
	rotation.y = yaw


# ---------- Armado de las articulaciones ----------

func _articulacion(padre: Node3D, pos_modelo: Vector3, pos_padre: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos_modelo - pos_padre
	padre.add_child(n)
	return n


func _armar_esqueleto() -> void:
	var piezas: Array[MeshInstance3D] = []
	_juntar_mallas(self, piezas)

	cuerpo = _articulacion(self, Vector3.ZERO, Vector3.ZERO)
	var p_torso := Vector3(0, 1.12, 0)
	var p_cabeza := Vector3(0, 1.86, 0)
	var p_hom_i := Vector3(-0.33, 1.66, 0)
	var p_hom_d := Vector3(0.33, 1.66, 0)
	var p_codo_i := Vector3(-0.41, 1.24, 0)
	var p_codo_d := Vector3(0.41, 1.24, 0)
	var p_cad_i := Vector3(-0.19, 1.10, -0.02)
	var p_cad_d := Vector3(0.19, 1.10, -0.02)
	var p_rod_i := Vector3(-0.22, 0.66, 0)
	var p_rod_d := Vector3(0.22, 0.66, 0)

	torso = _articulacion(cuerpo, p_torso, Vector3.ZERO)
	cabeza = _articulacion(torso, p_cabeza, p_torso)
	hombro_i = _articulacion(torso, p_hom_i, p_torso)
	hombro_d = _articulacion(torso, p_hom_d, p_torso)
	codo_i = _articulacion(hombro_i, p_codo_i, p_hom_i)
	codo_d = _articulacion(hombro_d, p_codo_d, p_hom_d)
	cadera_i = _articulacion(cuerpo, p_cad_i, Vector3.ZERO)
	cadera_d = _articulacion(cuerpo, p_cad_d, Vector3.ZERO)
	rodilla_i = _articulacion(cadera_i, p_rod_i, p_cad_i)
	rodilla_d = _articulacion(cadera_d, p_rod_d, p_cad_d)

	for m in piezas:
		var destino := _grupo_de(m)
		var gt := m.global_transform
		m.get_parent().remove_child(m)
		destino.add_child(m)
		m.global_transform = gt


func _juntar_mallas(n: Node, lista: Array[MeshInstance3D]) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			lista.append(c)
		_juntar_mallas(c, lista)


# Decide a qué articulación va cada pieza, por su nombre en Blender.
func _grupo_de(m: MeshInstance3D) -> Node3D:
	var n := String(m.name).to_lower()
	# Posición de la pieza en el espacio del modelo
	var p: Vector3 = (global_transform.affine_inverse() * m.global_transform).origin
	var izq := n.begins_with("left") or (p.x < 0.0 and not n.begins_with("right"))

	for clave in ["pupil", "ear", "head", "eye", "jaw", "lip", "nose", "nostril", "tongue", "teeth", "mouth"]:
		if n.contains(clave):
			return cabeza
	if n.begins_with("left") or n.begins_with("right"):
		if n.contains("upper arm") or n.contains("short sleeve") or n.contains("sleeve cuff"):
			return hombro_i if izq else hombro_d
		if n.contains("elbow") or n.contains("forearm") or n.contains("palm") or n.contains("finger") or n.contains("thumb"):
			return codo_i if izq else codo_d
		if n.contains("hip") or n.contains("upper trouser") or n.contains("knee"):
			return cadera_i if izq else cadera_d
		if n.contains("lower trouser") or n.contains("trouser cuff") or n.contains("boot"):
			return rodilla_i if izq else rodilla_d
		if n.contains("collar"):
			return torso
	if n.contains("sleeve patch"):
		return hombro_d if p.x > 0.0 else hombro_i
	if n.contains("belt") or n.contains("buckle") or n.contains("lower hem"):
		return cuerpo
	if p.y > 1.12:
		return torso
	# Por las dudas: piezas sin nombre conocido según la altura
	if p.y < 0.66:
		return rodilla_i if p.x < 0.0 else rodilla_d
	return cadera_i if p.x < 0.0 else cadera_d


func _armar_cigarro() -> void:
	# Cigarro en la mano derecha, con una brasa que brilla al pitar
	cigarro = Node3D.new()
	cigarro.position = Vector3(0.39, 0.80, 0.14) - Vector3(0.41, 1.24, 0)
	codo_d.add_child(cigarro)
	var cil := CylinderMesh.new()
	cil.top_radius = 0.012
	cil.bottom_radius = 0.012
	cil.height = 0.12
	var mi := MeshInstance3D.new()
	mi.mesh = cil
	mi.rotation_degrees.x = 90.0
	mi.position.z = 0.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.9, 0.85)
	mi.material_override = mat
	cigarro.add_child(mi)
	var punta := MeshInstance3D.new()
	var esf := SphereMesh.new()
	esf.radius = 0.014
	esf.height = 0.028
	punta.mesh = esf
	punta.position.z = 0.11
	var mat_b := StandardMaterial3D.new()
	mat_b.albedo_color = Color(1.0, 0.35, 0.05)
	mat_b.emission_enabled = true
	mat_b.emission = Color(1.0, 0.35, 0.05)
	mat_b.emission_energy_multiplier = 3.0
	punta.material_override = mat_b
	cigarro.add_child(punta)
	brasa = OmniLight3D.new()
	brasa.light_color = Color(1.0, 0.45, 0.1)
	brasa.omni_range = 1.2
	brasa.light_energy = 0.0
	brasa.position.z = 0.12
	cigarro.add_child(brasa)
	cigarro.visible = false


func _armar_colision() -> void:
	# Cápsula para que el jugador no lo atraviese
	colision = AnimatableBody3D.new()
	colision.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3 / ESCALA
	cap.height = 1.75 / ESCALA
	cs.shape = cap
	cs.position.y = 0.9 / ESCALA
	colision.add_child(cs)
	add_child(colision)


# ---------- Lógica ----------

func _process(delta: float) -> void:
	t += delta
	enfriamiento_mirar = maxf(enfriamiento_mirar - delta, 0.0)
	var jugador: Node3D = main.get("jugador")
	var ve := _te_ve(jugador)

	if ve and t_mirar <= 0.0 and enfriamiento_mirar <= 0.0:
		t_mirar = TIEMPO_MIRAR
		enfriamiento_mirar = TIEMPO_MIRAR + 12.0

	var accion := ""
	var moviendo := false
	if t_mirar > 0.0:
		t_mirar -= delta
		accion = "quieto"
		# Se da vuelta hacia vos
		var d := jugador.global_position - global_position
		_girar_hacia(atan2(d.x, d.z), delta * 0.6)
	else:
		var paso: Dictionary = RUTINA[paso_idx]
		if paso.has("ir"):
			moviendo = _caminar_hacia(paso["ir"], delta, jugador)
			accion = "caminar"
			if not moviendo and _llego(paso["ir"]):
				_siguiente()
		else:
			if not _llego(paso["pos"]):
				moviendo = _caminar_hacia(paso["pos"], delta, jugador)
				accion = "caminar"
			else:
				_girar_hacia(deg_to_rad(paso["mira"]), delta)
				accion = paso["accion"]
				t_accion += delta
				if t_accion >= paso["seg"]:
					_siguiente()

	if not moviendo:
		velocidad_actual = move_toward(velocidad_actual, 0.0, delta * 4.0)
	_puertas()
	_animar(accion, delta, jugador)


func _siguiente() -> void:
	paso_idx = (paso_idx + 1) % RUTINA.size()
	t_accion = 0.0


func _llego(destino: Vector2) -> bool:
	return Vector2(global_position.x, global_position.z).distance_to(destino) < 0.08


func _caminar_hacia(destino: Vector2, delta: float, jugador: Node3D) -> bool:
	var aqui := Vector2(global_position.x, global_position.z)
	var d := destino - aqui
	var dist := d.length()
	if dist < 0.08:
		return false
	var rumbo := atan2(d.x, d.y)
	_girar_hacia(rumbo, delta)
	# Si estás justo adelante, espera
	if jugador:
		var pj := Vector2(jugador.global_position.x, jugador.global_position.z)
		var adelante := Vector2(sin(yaw), cos(yaw))
		var rel := pj - aqui
		if rel.length() < 1.0 and rel.normalized().dot(adelante) > 0.5:
			return false
	# Frena para girar: no camina de costado
	var error := absf(angle_difference(yaw, rumbo))
	var factor := clampf(1.0 - error / 1.2, 0.0, 1.0)
	velocidad_actual = move_toward(velocidad_actual, VEL_CAMINAR * factor, delta * 3.0)
	var avance := minf(velocidad_actual * delta, dist)
	var dir := d / dist
	global_position += Vector3(dir.x, 0.0, dir.y) * avance
	return true


func _girar_hacia(objetivo: float, delta: float) -> void:
	var diff := angle_difference(yaw, objetivo)
	yaw += clampf(diff, -VEL_GIRO * delta, VEL_GIRO * delta)
	rotation.y = yaw


func _te_ve(jugador: Node3D) -> bool:
	if jugador == null or not jugador.is_inside_tree():
		return false
	var ojos := global_position + Vector3(0, 1.65, 0)
	var objetivo := jugador.global_position + Vector3(0, 1.4, 0)
	var d := objetivo - ojos
	if d.length() > DIST_VER:
		return false
	var adelante := Vector3(sin(yaw), 0, cos(yaw))
	if Vector3(d.x, 0, d.z).normalized().dot(adelante) < 0.35:
		return false
	var consulta := PhysicsRayQueryParameters3D.create(ojos, objetivo)
	consulta.exclude = [colision.get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(consulta)
	return r.is_empty() or r["collider"] == jugador


# Abre las puertas que tiene adelante y las cierra cuando ya pasó.
func _puertas() -> void:
	var lista = main.get("puertas")
	if lista == null:
		return
	var aqui := global_position + Vector3(0, 1.0, 0)
	for p in lista:
		if not p.has_meta("tween"):
			p.set_meta("tween", 0)   # evita un error de main.gd la primera vez que se abre
		var centro: Vector3 = p.get_meta("centro")
		var dist := aqui.distance_to(centro)
		if dist < 1.5 and not p.get_meta("abierta") and velocidad_actual > 0.1:
			main.call("_alternar_puerta", p)
			puertas_abiertas.append(p)
	for p in puertas_abiertas.duplicate():
		var centro: Vector3 = p.get_meta("centro")
		if aqui.distance_to(centro) > 2.4:
			if p.get_meta("abierta"):
				main.call("_alternar_puerta", p)
			puertas_abiertas.erase(p)


# ---------- Animación ----------

func _animar(accion: String, delta: float, jugador: Node3D) -> void:
	var o := {}
	for j in [torso, cabeza, hombro_i, hombro_d, codo_i, codo_d, cadera_i, cadera_d, rodilla_i, rodilla_d]:
		o[j] = Vector3.ZERO
	var alto_cuerpo := 0.0
	var respira := sin(t * 1.6) * 0.015
	o[torso] = Vector3(respira, 0, 0)
	o[codo_i] = Vector3(-0.15, 0, 0)
	o[codo_d] = Vector3(-0.15, 0, 0)
	var cabeza_libre := true
	cigarro.visible = accion == "fumar"
	var energia_brasa := 0.0

	# Ciclo de pasos (aunque frene, termina el paso suave)
	var ritmo := velocidad_actual / VEL_CAMINAR
	fase += delta * velocidad_actual * 5.2
	if ritmo > 0.02:
		var s := sin(fase)
		var c := cos(fase)
		o[cadera_i] = Vector3(-s * 0.5 * ritmo, 0, 0)
		o[cadera_d] = Vector3(s * 0.5 * ritmo, 0, 0)
		o[rodilla_i] = Vector3((0.08 + maxf(0.0, c) * 0.85) * ritmo, 0, 0)
		o[rodilla_d] = Vector3((0.08 + maxf(0.0, -c) * 0.85) * ritmo, 0, 0)
		o[hombro_i] = Vector3(s * 0.4 * ritmo, 0, 0)
		o[hombro_d] = Vector3(-s * 0.4 * ritmo, 0, 0)
		o[codo_i] = Vector3(-0.2 - maxf(0.0, -s) * 0.35 * ritmo, 0, 0)
		o[codo_d] = Vector3(-0.2 - maxf(0.0, s) * 0.35 * ritmo, 0, 0)
		o[torso] = Vector3(0.06 * ritmo + respira, s * 0.09 * ritmo, 0)
		alto_cuerpo = (1.0 - cos(fase * 2.0)) * 0.025 * ritmo - 0.02 * ritmo

	match accion:
		"compu":
			# Teclea: antebrazos hacia adelante con un tecleo nervioso
			o[hombro_i] = Vector3(-0.35, 0, 0.1)
			o[hombro_d] = Vector3(-0.35, 0, -0.1)
			o[codo_i] = Vector3(-1.15 + sin(t * 17.0) * 0.06, 0, 0)
			o[codo_d] = Vector3(-1.15 + sin(t * 15.0 + 1.0) * 0.06, 0, 0)
			o[torso] = Vector3(0.12, 0, 0)
			o[cabeza] = Vector3(0.18 + sin(t * 0.7) * 0.05, sin(t * 0.4) * 0.15, 0)
			cabeza_libre = false
		"lavar":
			# Se frota las manos frente a la pileta y se mira al espejo
			var f := sin(t * 9.0)
			o[hombro_i] = Vector3(-0.45, 0, 0.25 + f * 0.05)
			o[hombro_d] = Vector3(-0.45, 0, -0.25 - f * 0.05)
			o[codo_i] = Vector3(-1.0, 0, 0)
			o[codo_d] = Vector3(-1.0, 0, 0)
			o[torso] = Vector3(0.2, 0, 0)
			o[cabeza] = Vector3(0.05 if fmod(t, 4.0) > 2.0 else 0.35, 0, 0)
			cabeza_libre = false
		"contar":
			# Recorre los niveles del estante con la vista y va señalando cada caja
			var nivel := fmod(t_accion, 6.0) / 6.0            # de arriba a abajo
			var lado := sin(t_accion * 1.3)
			var toque := absf(sin(t_accion * 3.2))
			o[cabeza] = Vector3(lerpf(-0.45, 0.4, nivel), lado * 0.35, 0)
			o[hombro_d] = Vector3(lerpf(-1.9, -0.9, nivel) - toque * 0.12, lado * 0.25, -0.1)
			o[codo_d] = Vector3(-0.25, 0, 0)
			o[hombro_i] = Vector3(-0.2, 0, 0.15)
			o[codo_i] = Vector3(-1.4, 0, 0)                   # sostiene la planilla
			o[torso] = Vector3(lerpf(-0.05, 0.15, nivel), lado * 0.1, 0)
			cabeza_libre = false
		"fumar":
			# Cada tanto se lleva el cigarro a la boca y pita
			var ciclo := fmod(t_accion, 5.0)
			var a_la_boca := ciclo > 3.2 and ciclo < 4.6
			if a_la_boca:
				o[hombro_d] = Vector3(-1.0, -0.5, -0.8)
				o[codo_d] = Vector3(-1.6, 0, 0)
				energia_brasa = 1.6
			else:
				o[hombro_d] = Vector3(-0.15, 0, -0.05)
				o[codo_d] = Vector3(-1.1, 0, 0)
				energia_brasa = 0.35
			o[hombro_i] = Vector3(0.05, 0, 0.12)
			o[codo_i] = Vector3(-0.1, 0, 0)
			o[cabeza] = Vector3(-0.15 if a_la_boca else 0.0, sin(t_accion * 0.35) * 0.5, 0)
			cabeza_libre = false
		"mirar":
			# Se queda parado mirando el fondo del pasillo, como si oyera algo
			o[cabeza] = Vector3(-0.05, sin(t_accion * 1.1) * 0.45, 0)
			cabeza_libre = false
		"quieto":
			o[hombro_i] = Vector3(0, 0, 0.03)
			o[hombro_d] = Vector3(0, 0, -0.03)

	# Si estás cerca, la cabeza te sigue (y es lo primero que hace al verte)
	var mira_obj := Vector2.ZERO
	var siguiendo := false
	if jugador and global_position.distance_to(jugador.global_position) < DIST_SEGUIR:
		var d := jugador.global_position + Vector3(0, 1.5, 0) - (global_position + Vector3(0, 1.65, 0))
		var rel_yaw := angle_difference(yaw, atan2(d.x, d.z))
		if absf(rel_yaw) < 1.6 and (t_mirar > 0.0 or _te_ve(jugador)):
			var horiz := Vector2(d.x, d.z).length()
			mira_obj = Vector2(clampf(rel_yaw, -1.2, 1.2), clampf(-atan2(d.y, horiz), -0.5, 0.5))
			siguiendo = true
	mira_cabeza = mira_cabeza.lerp(mira_obj, 1.0 - exp(-6.0 * delta))
	if siguiendo or t_mirar > 0.0:
		# El torso acompaña un poco el giro
		o[cabeza] = Vector3(mira_cabeza.y, mira_cabeza.x * 0.75, 0)
		o[torso] = Vector3(o[torso].x, mira_cabeza.x * 0.25, 0)
	elif cabeza_libre:
		# Mira alrededor de vez en cuando
		o[cabeza] = Vector3(o[cabeza].x + sin(t * 0.37) * 0.05, o[cabeza].y + sin(t * 0.23) * 0.3, 0)

	var k := 1.0 - exp(-10.0 * delta)
	for j in o:
		var actual: Vector3 = j.rotation
		j.rotation = actual.lerp(o[j], k)
	cuerpo.position.y = lerpf(cuerpo.position.y, alto_cuerpo / ESCALA, k)
	brasa.light_energy = lerpf(brasa.light_energy, energia_brasa, 1.0 - exp(-4.0 * delta))
