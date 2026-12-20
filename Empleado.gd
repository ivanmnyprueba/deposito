extends Node3D
# Empleado genérico: variantes del modelo de Blender (character/Untitled.glb).
#
# Misma idea que NPC.gd (el operario original): el modelo viene en piezas
# sueltas, las agrupamos en articulaciones y las movemos por código. Acá cada
# empleado tiene su propia ropa, accesorios y rutina, que se definen en el
# diccionario `config` (lo arma Empleados.gd antes de agregarlo a la escena).
#
# Para no gastar performance, las piezas de cada articulación se unen en UNA
# malla (una superficie por material): ~35 superficies por empleado en vez de ~90.
#
# Nombres de articulaciones iguales a NPC.gd (cuerpo, torso, cabeza, hombro_i...)
# porque Destruccion.gd los usa para desarmar al empleado si lo chocás.

const MODELO := "res://character/Untitled.glb"
const PIEL_BASE := Color(0.8379, 0.5926, 0.5064)
const VEL_GIRO := 5.0
const DIST_VER := 7.5
const DIST_SEGUIR := 6.0
const TIEMPO_MIRAR := 3.0

static var _cache_mat := {}

var config := {}
var main: Node
var escala := 0.72
var vel_caminar := 1.15
var dialogo := ""
var nombre := ""
var rutina: Array = []

var cuerpo: Node3D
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
var colision: AnimatableBody3D
var props := {}

var paso_idx := 0
var t_accion := 0.0
var fase := 0.0
var velocidad_actual := 0.0
var yaw := 0.0
var t_mirar := 0.0
var enfriamiento_mirar := 0.0
var mira_cabeza := Vector2.ZERO
var puertas_abiertas: Array = []
var t := 0.0
var lleva_caja := false
var rng := RandomNumberGenerator.new()
var cuadro := 0
var ojo_y := 1.65
var t_bloq := 0.0


func _ready() -> void:
	main = get_tree().current_scene
	rng.randomize()
	escala = float(config.get("escala", 0.72))
	vel_caminar = float(config.get("vel", 1.15))
	dialogo = String(config.get("dialogo", ""))
	nombre = String(config.get("nombre", "el empleado"))
	rutina = config.get("rutina", []).duplicate(true)
	add_to_group("empleados")
	add_to_group("no_unir")       # se mueve: el Optimizador no lo junta con el piso
	var p0: Vector2 = rutina[0]["pos"]
	yaw = deg_to_rad(float(rutina[0]["mira"]))
	var ancho := float(config.get("ancho", 1.0))
	transform = Transform3D(Basis.from_scale(Vector3(escala * ancho, escala, escala * ancho)), Vector3(p0.x, 0.0, p0.y))
	_armar_esqueleto()
	_armar_accesorios()
	_armar_colision()
	rotation.y = yaw
	ojo_y = 2.3 * escala


# ---------- Armado ----------

func _articulacion(padre: Node3D, pos_modelo: Vector3, pos_padre: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos_modelo - pos_padre
	padre.add_child(n)
	return n


func _armar_esqueleto() -> void:
	var modelo: Node3D = (load(MODELO) as PackedScene).instantiate()
	add_child(modelo)
	var piezas: Array[MeshInstance3D] = []
	_juntar_mallas(modelo, piezas)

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

	# Reparto de piezas por articulación, ya con la ropa de este empleado
	var por_joint := {}
	for m in piezas:
		if _omitir(String(m.name).to_lower()):
			continue
		var destino := _grupo_de(m)
		if not por_joint.has(destino):
			por_joint[destino] = []
		por_joint[destino].append(m)
	for j: Node3D in por_joint:
		_unir_en(j, por_joint[j])
	modelo.queue_free()


func _juntar_mallas(n: Node, lista: Array[MeshInstance3D]) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			lista.append(c)
		_juntar_mallas(c, lista)


# Piezas que no se ven según la config (chaleco reflectivo, credencial)
func _omitir(n: String) -> bool:
	if not config.get("chaleco", false):
		for k in ["vest", "horizontal reflective", "vertical reflective", "sleeve patch"]:
			if n.begins_with(k):
				return true
	if not config.get("credencial", true):
		for k in ["lanyard", "id badge"]:
			if n.begins_with(k):
				return true
	return false


# Une todas las piezas de una articulación en una sola malla (una superficie por material)
func _unir_en(joint: Node3D, lista: Array) -> void:
	var por_mat := {}
	for m: MeshInstance3D in lista:
		var rel := joint.global_transform.affine_inverse() * m.global_transform
		for s in m.mesh.get_surface_count():
			var mat := _variante(m.get_active_material(s))
			if not por_mat.has(mat):
				por_mat[mat] = SurfaceTool.new()
				(por_mat[mat] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
			(por_mat[mat] as SurfaceTool).append_from(m.mesh, s, rel)
	var malla := ArrayMesh.new()
	for mat in por_mat:
		var st: SurfaceTool = por_mat[mat]
		st.commit(malla)
		malla.surface_set_material(malla.get_surface_count() - 1, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.name = "piezas"
	var con_sombra: bool = joint == torso or joint == cuerpo or joint == cadera_i or joint == cadera_d \
		or joint == rodilla_i or joint == rodilla_d
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if con_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	joint.add_child(mi)


# Material con los colores de este empleado (se comparten entre iguales)
func _variante(mat: Material) -> Material:
	if not (mat is BaseMaterial3D):
		return mat
	var col := (mat as BaseMaterial3D).albedo_color
	var nuevo := Color(-1, 0, 0)
	var piel: Color = config.get("piel", PIEL_BASE)
	var camisa: Color = config.get("camisa", Color(0.1718, 0.2348, 0.3575))
	var pantalon: Color = config.get("pantalon", Color(0.1718, 0.2348, 0.3575))
	match mat.resource_name:
		"Skin - warm peach", "Skin creases", "Nose and ear highlights":
			nuevo = Color(col.r * piel.r / PIEL_BASE.r, col.g * piel.g / PIEL_BASE.g, col.b * piel.b / PIEL_BASE.b)
		"Navy work polo":
			nuevo = camisa
		"Polo collar":
			nuevo = camisa.lightened(0.25)
		"Dark navy work trousers":
			nuevo = pantalon
		"Trouser folds":
			nuevo = pantalon.lightened(0.15)
		"Brown work boots":
			nuevo = config.get("botas", col)
		"Hi-vis yellow green":
			nuevo = config.get("chaleco_color", col)
		"Lanyard blue":
			nuevo = config.get("cordon", col)
	if nuevo.r < 0.0:
		return mat
	var clave := "%s|%s" % [mat.resource_name, nuevo.to_html()]
	if not _cache_mat.has(clave):
		var d := mat.duplicate() as BaseMaterial3D
		d.albedo_color = nuevo
		_cache_mat[clave] = d
	return _cache_mat[clave]


# Decide a qué articulación va cada pieza, por su nombre en Blender (igual que NPC.gd).
func _grupo_de(m: MeshInstance3D) -> Node3D:
	var n := String(m.name).to_lower()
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
	if p.y < 0.66:
		return rodilla_i if p.x < 0.0 else rodilla_d
	return cadera_i if p.x < 0.0 else cadera_d


func _mat_color(c: Color, rugosidad := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugosidad
	return m


func _pieza(padre: Node3D, malla: Mesh, c: Color, pos: Vector3, rot_grados := Vector3.ZERO, esc := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = _mat_color(c)
	mi.position = pos
	mi.rotation_degrees = rot_grados
	mi.scale = esc
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(mi)
	return mi


func _caja_mesh(tam: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = tam
	return b


func _esfera(radio: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radio
	s.height = radio * 2.0
	s.radial_segments = 12
	s.rings = 6
	return s


# Posición en el modelo -> local de una articulación (las articulaciones no giran en reposo)
func _local(joint: Node3D, pos_modelo: Vector3) -> Vector3:
	var p := pos_modelo
	var n: Node3D = joint
	while n != self:
		p -= n.position
		n = n.get_parent()
	return p


func _armar_accesorios() -> void:
	var c := config
	# --- Cabeza ---
	if c.has("casco"):
		var col: Color = c["casco"]
		_pieza(cabeza, _esfera(0.29), col, _local(cabeza, Vector3(0, 2.50, -0.02)), Vector3.ZERO, Vector3(1.0, 0.55, 1.0))
		_pieza(cabeza, _caja_mesh(Vector3(0.40, 0.03, 0.17)), col, _local(cabeza, Vector3(0, 2.43, 0.25)), Vector3(8, 0, 0))
	if c.has("gorra"):
		var col: Color = c["gorra"]
		_pieza(cabeza, _esfera(0.27), col, _local(cabeza, Vector3(0, 2.50, -0.02)), Vector3.ZERO, Vector3(1.0, 0.5, 1.0))
		_pieza(cabeza, _caja_mesh(Vector3(0.32, 0.02, 0.20)), col, _local(cabeza, Vector3(0, 2.44, 0.28)), Vector3(12, 0, 0))
	if c.has("pelo"):
		var col: Color = c["pelo"]
		match String(c.get("peinado", "lados")):
			"lados":
				for lado in [-1.0, 1.0]:
					_pieza(cabeza, _esfera(0.075), col, _local(cabeza, Vector3(0.245 * lado, 2.24, -0.04)), Vector3.ZERO, Vector3(0.6, 1.5, 1.4))
				_pieza(cabeza, _esfera(0.12), col, _local(cabeza, Vector3(0, 2.25, -0.21)), Vector3.ZERO, Vector3(1.8, 1.0, 0.6))
			"jopo":
				_pieza(cabeza, _esfera(0.26), col, _local(cabeza, Vector3(0, 2.50, -0.01)), Vector3.ZERO, Vector3(1.0, 0.45, 1.05))
				for lado in [-1.0, 1.0]:
					_pieza(cabeza, _esfera(0.05), col, _local(cabeza, Vector3(0.245 * lado, 2.30, 0.02)), Vector3.ZERO, Vector3(0.6, 2.0, 1.4))
	if c.get("lentes", false):
		var col := Color(0.05, 0.05, 0.06)
		for lado in [-1.0, 1.0]:
			var to := TorusMesh.new()
			to.inner_radius = 0.085
			to.outer_radius = 0.105
			_pieza(cabeza, to, col, _local(cabeza, Vector3(0.095 * lado, 2.29, 0.30)), Vector3(90, 0, 0))
			_pieza(cabeza, _caja_mesh(Vector3(0.01, 0.012, 0.30)), col, _local(cabeza, Vector3(0.235 * lado, 2.30, 0.14)))
		_pieza(cabeza, _caja_mesh(Vector3(0.06, 0.015, 0.015)), col, _local(cabeza, Vector3(0, 2.30, 0.31)))
	if c.get("bigote", false):
		var cap := CapsuleMesh.new()
		cap.radius = 0.028
		cap.height = 0.26
		_pieza(cabeza, cap, c.get("pelo", Color(0.1, 0.08, 0.07)), _local(cabeza, Vector3(0, 1.99, 0.34)), Vector3(0, 0, 90))
	# --- Torso ---
	if c.has("corbata"):
		var col: Color = c["corbata"]
		_pieza(torso, _caja_mesh(Vector3(0.075, 0.5, 0.025)), col, _local(torso, Vector3(0, 1.46, 0.175)))
		_pieza(torso, _caja_mesh(Vector3(0.09, 0.07, 0.04)), col, _local(torso, Vector3(0, 1.74, 0.17)))
	# --- Objetos en las manos (se muestran según la acción) ---
	var mano_d := Vector3(0.39, 0.86, 0.12)
	var mano_i := Vector3(-0.39, 0.86, 0.12)
	var items: Array = c.get("items", [])
	if "taza" in items:
		var g := Node3D.new()
		g.position = _local(codo_d, mano_d)
		codo_d.add_child(g)
		var cil := CylinderMesh.new()
		cil.top_radius = 0.05
		cil.bottom_radius = 0.042
		cil.height = 0.10
		_pieza(g, cil, Color(0.93, 0.93, 0.9), Vector3(0, 0.03, 0))
		var asa := TorusMesh.new()
		asa.inner_radius = 0.02
		asa.outer_radius = 0.03
		_pieza(g, asa, Color(0.93, 0.93, 0.9), Vector3(0.055, 0.03, 0), Vector3(90, 0, 0))
		_pieza(g, _esfera(0.044), Color(0.22, 0.12, 0.06), Vector3(0, 0.075, 0), Vector3.ZERO, Vector3(1, 0.1, 1))
		g.visible = false
		props["taza"] = g
	if "tablet" in items:
		var g := Node3D.new()
		g.position = _local(codo_i, mano_i)
		codo_i.add_child(g)
		_pieza(g, _caja_mesh(Vector3(0.22, 0.30, 0.02)), Color(0.12, 0.12, 0.14), Vector3(0.03, 0.05, 0.04))
		_pieza(g, _caja_mesh(Vector3(0.19, 0.26, 0.005)), Color(0.35, 0.65, 0.85), Vector3(0.03, 0.05, 0.052))
		g.visible = false
		props["tablet"] = g
	if "planilla" in items:
		var g := Node3D.new()
		g.position = _local(codo_i, mano_i)
		codo_i.add_child(g)
		_pieza(g, _caja_mesh(Vector3(0.22, 0.30, 0.015)), Color(0.45, 0.32, 0.18), Vector3(0.03, 0.05, 0.04))
		_pieza(g, _caja_mesh(Vector3(0.19, 0.27, 0.005)), Color(0.95, 0.95, 0.9), Vector3(0.03, 0.05, 0.05))
		g.visible = false
		props["tablet"] = g
	if "telefono" in items:
		var g := Node3D.new()
		g.position = _local(codo_d, mano_d)
		codo_d.add_child(g)
		_pieza(g, _caja_mesh(Vector3(0.05, 0.14, 0.02)), Color(0.08, 0.08, 0.09), Vector3(0, 0.04, 0))
		g.visible = false
		props["telefono"] = g
	if "caja" in items:
		var g := Node3D.new()
		g.position = _local(torso, Vector3(0, 1.38, 0.40))
		torso.add_child(g)
		_pieza(g, _caja_mesh(Vector3(0.40, 0.30, 0.32)), Color(0.72, 0.55, 0.35), Vector3.ZERO)
		_pieza(g, _caja_mesh(Vector3(0.405, 0.03, 0.05)), Color(0.85, 0.78, 0.6), Vector3(0, 0.0, 0.0))
		g.visible = false
		props["caja"] = g
	if "escoba" in items:
		var g := Node3D.new()
		g.position = _local(torso, Vector3(0.20, 1.05, 0.42))
		g.rotation_degrees.x = -22.0
		torso.add_child(g)
		var palo := CylinderMesh.new()
		palo.top_radius = 0.014
		palo.bottom_radius = 0.014
		palo.height = 1.7
		_pieza(g, palo, Color(0.55, 0.40, 0.22), Vector3(0, 0.1, 0))
		_pieza(g, _caja_mesh(Vector3(0.42, 0.07, 0.12)), Color(0.75, 0.62, 0.2), Vector3(0, -0.77, 0.0))
		props["escoba"] = g


func _armar_colision() -> void:
	colision = AnimatableBody3D.new()
	colision.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3 / escala
	cap.height = 1.75 / escala
	cs.shape = cap
	cs.position.y = 0.9 / escala
	colision.add_child(cs)
	# Jolt no acepta escala despareja en cápsulas: compensamos el "ancho" del empleado
	colision.scale = Vector3(scale.y / scale.x, 1.0, scale.y / scale.z)
	add_child(colision)


# ---------- Lógica ----------

func _process(delta: float) -> void:
	if main == null:
		return
	t += delta
	cuadro += 1
	enfriamiento_mirar = maxf(enfriamiento_mirar - delta, 0.0)
	var jugador: Node3D = main.get("jugador")
	var lejos := jugador != null and global_position.distance_to(jugador.global_position) > 40.0
	var ve := _te_ve(jugador) if (cuadro % 3 == 0 and not lejos) else false

	if ve and t_mirar <= 0.0 and enfriamiento_mirar <= 0.0 and config.get("mira_al_jugador", true):
		t_mirar = TIEMPO_MIRAR
		enfriamiento_mirar = TIEMPO_MIRAR + 20.0

	var accion := ""
	var moviendo := false
	if t_mirar > 0.0:
		t_mirar -= delta
		accion = "quieto"
		var d := jugador.global_position - global_position
		_girar_hacia(atan2(d.x, d.z), delta * 0.6)
	else:
		var paso: Dictionary = rutina[paso_idx]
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
				_girar_hacia(deg_to_rad(float(paso["mira"])), delta)
				accion = String(paso["accion"])
				var antes := t_accion
				t_accion += delta
				_eventos_accion(paso, antes, t_accion)
				if t_accion >= float(paso["seg"]):
					_siguiente()

	if not moviendo:
		velocidad_actual = move_toward(velocidad_actual, 0.0, delta * 4.0)
	_puertas()
	if not lejos or cuadro % 4 == 0:
		_animar(accion, delta, jugador)


# Cosas que pasan en un momento de la acción (agarrar o dejar una caja)
func _eventos_accion(paso: Dictionary, antes: float, ahora: float) -> void:
	var seg := float(paso["seg"])
	match String(paso["accion"]):
		"tomar":
			if antes < seg * 0.6 and ahora >= seg * 0.6:
				lleva_caja = true
		"dejar":
			if antes < seg * 0.6 and ahora >= seg * 0.6:
				lleva_caja = false
				var carro := get_parent().get_node_or_null("CarroPedidos")
				if carro and carro.has_method("sumar_caja"):
					carro.call("sumar_caja")


func _siguiente() -> void:
	paso_idx += 1
	t_accion = 0.0
	if paso_idx >= rutina.size():
		paso_idx = 0
		if config.get("generador", "") == "pedidos":
			rutina = _generar_pedidos(Vector2(global_position.x, global_position.z))


# Ciclo de picking: va a una ubicación al azar, toma una caja y la lleva al carro
func _generar_pedidos(desde: Vector2) -> Array:
	var zs := [-3.0, -5.6, -8.2, -10.8]
	var z: float = zs[rng.randi() % zs.size()]
	var pasos := []
	pasos.append({"ir": Vector2(6.0, -13.4)})
	pasos.append({"ir": Vector2(6.0, z)})
	pasos.append({"accion": "tablet", "pos": Vector2(6.0, z), "mira": 90.0, "seg": 3.0})
	pasos.append({"ir": Vector2(7.7, z)})
	pasos.append({"accion": "tomar", "pos": Vector2(7.7, z), "mira": 90.0, "seg": 4.0})
	pasos.append({"ir": Vector2(6.0, z)})
	pasos.append({"ir": Vector2(5.2, -11.0)})
	pasos.append({"accion": "dejar", "pos": Vector2(5.2, -11.6), "mira": 180.0, "seg": 3.5})
	return pasos


func _llego(destino: Vector2) -> bool:
	return Vector2(global_position.x, global_position.z).distance_to(destino) < 0.08


# ¿Hay alguien (jugador o empleado) justo adelante?
func _frente_ocupado(aqui: Vector2, jugador: Node3D) -> bool:
	var adelante := Vector2(sin(yaw), cos(yaw))
	var otros: Array = get_tree().get_nodes_in_group("empleados")
	var orig := main.get_node_or_null("Untitled")
	if orig:
		otros.append(orig)
	if jugador:
		otros.append(jugador)
	for o in otros:
		if o == self or not is_instance_valid(o):
			continue
		var rel := Vector2((o as Node3D).global_position.x, (o as Node3D).global_position.z) - aqui
		if rel.length() < 1.0 and rel.normalized().dot(adelante) > 0.5:
			return true
	return false


func _caminar_hacia(destino: Vector2, delta: float, jugador: Node3D) -> bool:
	var aqui := Vector2(global_position.x, global_position.z)
	var d := destino - aqui
	var dist := d.length()
	if dist < 0.08:
		return false
	var rumbo := atan2(d.x, d.y)
	_girar_hacia(rumbo, delta)
	if cuadro % 2 == 0:
		if _frente_ocupado(aqui, jugador):
			t_bloq += delta * 2.0
		else:
			t_bloq = 0.0
	# Espera si hay alguien adelante, pero no para siempre (dos empleados enfrentados)
	if t_bloq > 0.0 and t_bloq < 3.0:
		return false
	var error := absf(angle_difference(yaw, rumbo))
	var factor := clampf(1.0 - error / 1.2, 0.0, 1.0)
	velocidad_actual = move_toward(velocidad_actual, vel_caminar * factor, delta * 3.0)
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
	var ojos := global_position + Vector3(0, ojo_y, 0)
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


func _puertas() -> void:
	var lista = main.get("puertas")
	if lista == null:
		return
	var aqui := global_position + Vector3(0, 1.0, 0)
	for p in lista:
		if not is_instance_valid(p):
			continue
		if not p.has_meta("tween"):
			p.set_meta("tween", 0)
		var centro: Vector3 = p.get_meta("centro")
		if aqui.distance_to(centro) < 1.5 and not p.get_meta("abierta") and velocidad_actual > 0.1:
			main.call("_alternar_puerta", p)
			puertas_abiertas.append(p)
	for p in puertas_abiertas.duplicate():
		if not is_instance_valid(p):
			puertas_abiertas.erase(p)
			continue
		var centro: Vector3 = p.get_meta("centro")
		if aqui.distance_to(centro) > 2.4:
			if p.get_meta("abierta"):
				main.call("_alternar_puerta", p)
			puertas_abiertas.erase(p)


# ---------- Animación ----------

func _mostrar(nombre: String, visible_: bool) -> void:
	if props.has(nombre):
		(props[nombre] as Node3D).visible = visible_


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
	var taza := false
	var tablet := false
	var telefono := false
	var escoba := props.has("escoba")
	var ta := t_accion

	var ritmo := velocidad_actual / vel_caminar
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

	# Con la escoba: agarra el palo con las dos manos y barre mientras camina
	if escoba and accion != "apoyado":
		var barre := sin(t * 2.4)
		o[hombro_d] = Vector3(-0.95, 0.0, -0.25)
		o[codo_d] = Vector3(-0.55, 0, 0)
		o[hombro_i] = Vector3(-0.85, 0.0, 0.3)
		o[codo_i] = Vector3(-0.75, 0, 0)
		o[torso] = Vector3(0.18 + respira, barre * 0.22 * clampf(ritmo + 0.4, 0.4, 1.0), 0)
		(props["escoba"] as Node3D).rotation_degrees = Vector3(-22.0 + barre * 4.0, barre * 14.0, 0.0)

	if lleva_caja and accion != "tomar" and accion != "dejar":
		o[hombro_i] = Vector3(-1.05, 0, 0.25)
		o[hombro_d] = Vector3(-1.05, 0, -0.25)
		o[codo_i] = Vector3(-0.55, 0, 0)
		o[codo_d] = Vector3(-0.55, 0, 0)
		o[torso] = Vector3(o[torso].x - 0.05, o[torso].y, 0)

	match accion:
		"sentado_compu":
			alto_cuerpo = -0.30
			o[cadera_i] = Vector3(-1.5, 0, 0)
			o[cadera_d] = Vector3(-1.5, 0, 0)
			o[rodilla_i] = Vector3(1.5, 0, 0)
			o[rodilla_d] = Vector3(1.5, 0, 0)
			o[hombro_i] = Vector3(-0.4, 0, 0.1)
			o[hombro_d] = Vector3(-0.4, 0, -0.1)
			o[codo_i] = Vector3(-1.1 + sin(t * 17.0) * 0.06, 0, 0)
			o[codo_d] = Vector3(-1.1 + sin(t * 14.0 + 1.0) * 0.06, 0, 0)
			o[torso] = Vector3(0.08, 0, 0)
			var alza := fmod(ta, 9.0) > 6.0 and fmod(ta, 9.0) < 7.2
			if alza:
				# Se estira y suspira
				o[hombro_i] = Vector3(-2.6, 0, 0.4)
				o[hombro_d] = Vector3(-2.6, 0, -0.4)
				o[codo_i] = Vector3(-0.2, 0, 0)
				o[codo_d] = Vector3(-0.2, 0, 0)
				o[torso] = Vector3(-0.2, 0, 0)
			o[cabeza] = Vector3(0.12 + sin(t * 0.7) * 0.05, sin(t * 0.4) * 0.15, 0)
			cabeza_libre = false
			taza = false
		"cafetera":
			# Aprieta el botón, espera, sirve
			o[hombro_d] = Vector3(-1.0, 0, -0.1)
			o[codo_d] = Vector3(-0.5 - maxf(0.0, sin(ta * 2.0)) * 0.25, 0, 0)
			o[hombro_i] = Vector3(-0.2, 0, 0.1)
			o[torso] = Vector3(0.15, 0, 0)
			o[cabeza] = Vector3(0.3, 0, 0)
			cabeza_libre = false
			taza = ta > 3.0
		"cafe":
			# Toma café despacio, de a sorbos
			var ciclo := fmod(ta, 5.0)
			var sorbo := ciclo > 2.8 and ciclo < 4.2
			taza = true
			if sorbo:
				o[hombro_d] = Vector3(-1.1, -0.35, -0.7)
				o[codo_d] = Vector3(-1.9, 0, 0)
				o[cabeza] = Vector3(-0.15, 0, 0)
			else:
				o[hombro_d] = Vector3(-0.2, 0, -0.1)
				o[codo_d] = Vector3(-1.2, 0, 0)
				o[cabeza] = Vector3(0.0, sin(ta * 0.5) * 0.5, 0)
			o[hombro_i] = Vector3(0.0, 0, 0.1)
			o[codo_i] = Vector3(-0.2, 0, 0)
			cabeza_libre = false
		"telefono":
			telefono = true
			o[hombro_d] = Vector3(-1.0, -0.3, -0.9)
			o[codo_d] = Vector3(-2.1, 0, 0)
			o[hombro_i] = Vector3(-0.5 + sin(ta * 2.3) * 0.15, 0.0, 0.3 + sin(ta * 1.7) * 0.2)
			o[codo_i] = Vector3(-0.9 + sin(ta * 3.1) * 0.2, 0, 0)
			o[torso] = Vector3(0.05, sin(ta * 0.9) * 0.15, 0)
			o[cabeza] = Vector3(0.1, 0.3, 0.18)
			cabeza_libre = false
		"pizarra":
			# Mira la pizarra con la cabeza para arriba y señala números
			o[hombro_d] = Vector3(-1.6 - abs(sin(ta * 0.8)) * 0.2, 0.0, -0.2)
			o[codo_d] = Vector3(-0.2, 0, 0)
			o[hombro_i] = Vector3(-0.2, 0, 0.1)
			o[codo_i] = Vector3(-1.2, 0, 0)
			tablet = props.has("tablet")
			o[cabeza] = Vector3(-0.3, sin(ta * 0.6) * 0.3, 0)
			cabeza_libre = false
		"tablet":
			tablet = true
			o[hombro_i] = Vector3(-0.6, 0, 0.15)
			o[codo_i] = Vector3(-1.1, 0, 0)
			o[hombro_d] = Vector3(-0.7, 0, -0.15)
			o[codo_d] = Vector3(-1.2 + sin(ta * 6.0) * 0.1, 0, 0)
			o[cabeza] = Vector3(0.45, sin(ta * 0.8) * 0.25, 0)
			o[torso] = Vector3(0.1, 0, 0)
			cabeza_libre = false
		"tomar":
			# Busca la caja con la vista, estira los brazos, la agarra y la trae al pecho
			var frac := clampf(ta / 4.0, 0.0, 1.0)
			var estira := sin(clampf(frac / 0.6, 0.0, 1.0) * PI * 0.5)
			var trae := clampf((frac - 0.6) / 0.4, 0.0, 1.0)
			var brazo := lerpf(-2.0 * estira, -1.05, trae)
			o[hombro_i] = Vector3(brazo, 0, 0.2)
			o[hombro_d] = Vector3(brazo, 0, -0.2)
			o[codo_i] = Vector3(lerpf(-0.2, -0.55, trae), 0, 0)
			o[codo_d] = Vector3(lerpf(-0.2, -0.55, trae), 0, 0)
			o[torso] = Vector3(lerpf(-0.12, -0.05, trae), 0, 0)
			o[cabeza] = Vector3(lerpf(-0.45, 0.1, trae), 0, 0)
			cabeza_libre = false
		"dejar":
			var frac := clampf(ta / 3.5, 0.0, 1.0)
			var suelta := clampf((frac - 0.6) / 0.4, 0.0, 1.0)
			var brazo := lerpf(-1.05, -0.35, suelta)
			o[hombro_i] = Vector3(brazo, 0, 0.2)
			o[hombro_d] = Vector3(brazo, 0, -0.2)
			o[codo_i] = Vector3(-0.55, 0, 0)
			o[codo_d] = Vector3(-0.55, 0, 0)
			o[torso] = Vector3(lerpf(0.0, 0.25, minf(frac / 0.6, 1.0)), 0, 0)
			cabeza_libre = false
		"apoyado":
			# Se apoya en la escoba y mira para cualquier lado
			o[hombro_d] = Vector3(-0.8, 0, -0.1)
			o[codo_d] = Vector3(-0.9, 0, 0)
			o[hombro_i] = Vector3(-0.2, 0, 0.1)
			o[codo_i] = Vector3(-1.2, 0, 0)
			o[torso] = Vector3(0.1 + respira, sin(ta * 0.5) * 0.1, 0.05)
			o[cadera_d] = Vector3(-0.15, 0, 0)
			o[cabeza] = Vector3(sin(ta * 0.9) * 0.1, sin(ta * 0.45) * 0.8, 0)
			(props["escoba"] as Node3D).rotation_degrees = Vector3(-5.0, 0, 0)
			cabeza_libre = false
		"vigilar":
			# Brazos cruzados, peso en una pierna, escaneando el lugar
			o[hombro_i] = Vector3(-0.7, 0.5, 0.55)
			o[hombro_d] = Vector3(-0.7, -0.5, -0.55)
			o[codo_i] = Vector3(-2.0, 0, 0)
			o[codo_d] = Vector3(-2.0, 0, 0)
			o[cadera_d] = Vector3(-0.12, 0, 0)
			o[torso] = Vector3(respira, sin(ta * 0.3) * 0.1, 0.04)
			o[cabeza] = Vector3(0.0, sin(ta * 0.5) * 0.7, 0)
			cabeza_libre = false
		"anotar":
			tablet = true
			o[hombro_i] = Vector3(-0.7, 0, 0.1)
			o[codo_i] = Vector3(-1.1, 0, 0)
			o[hombro_d] = Vector3(-0.8, 0, -0.1)
			o[codo_d] = Vector3(-1.4 + sin(ta * 9.0) * 0.08, 0, 0)
			o[cabeza] = Vector3(0.4, 0.0, 0)
			cabeza_libre = false
		"reloj":
			o[hombro_i] = Vector3(-1.0, 0, 0.1)
			o[codo_i] = Vector3(-1.8, 0, 0)
			o[cabeza] = Vector3(0.35, 0.0, 0)
			cabeza_libre = false
		"quieto":
			o[hombro_i] = Vector3(0, 0, 0.03)
			o[hombro_d] = Vector3(0, 0, -0.03)

	_mostrar("taza", taza)
	_mostrar("tablet", tablet)
	_mostrar("telefono", telefono)
	_mostrar("caja", lleva_caja)
	if props.has("escoba"):
		_mostrar("escoba", true)

	# Si estás cerca, la cabeza te sigue
	var mira_obj := Vector2.ZERO
	var siguiendo := false
	if jugador and config.get("mira_al_jugador", true) and global_position.distance_to(jugador.global_position) < DIST_SEGUIR:
		var d := jugador.global_position + Vector3(0, 1.5, 0) - (global_position + Vector3(0, ojo_y, 0))
		var rel_yaw := angle_difference(yaw, atan2(d.x, d.z))
		if absf(rel_yaw) < 1.6 and t_mirar > 0.0:
			var horiz := Vector2(d.x, d.z).length()
			mira_obj = Vector2(clampf(rel_yaw, -1.2, 1.2), clampf(-atan2(d.y, horiz), -0.5, 0.5))
			siguiendo = true
	mira_cabeza = mira_cabeza.lerp(mira_obj, 1.0 - exp(-6.0 * delta))
	if siguiendo or t_mirar > 0.0:
		o[cabeza] = Vector3(mira_cabeza.y, mira_cabeza.x * 0.75, 0)
		o[torso] = Vector3(o[torso].x, mira_cabeza.x * 0.25, 0)
	elif cabeza_libre:
		o[cabeza] = Vector3(o[cabeza].x + sin(t * 0.37) * 0.05, o[cabeza].y + sin(t * 0.23) * 0.3, 0)

	var k := 1.0 - exp(-10.0 * delta)
	for j in o:
		var actual: Vector3 = j.rotation
		j.rotation = actual.lerp(o[j], k)
	cuerpo.position.y = lerpf(cuerpo.position.y, alto_cuerpo / escala, k)
