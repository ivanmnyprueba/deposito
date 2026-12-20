extends Node3D
# Elevadorista: un compañero con su propio montacargas. Busca en recepción los
# palets que mandaste al CANAL y los estiba en la nave alta (Nave.gd le arma
# la ruta). No tiene colisión: se frena y toca bocina si le cerrás el paso.

const VEL := 2.2
const GIRO := 1.8
const HIDRAULICA := 0.8

var nave: Node
var nombre := ""
var casa := Vector3.ZERO
var casa_yaw := 0.0
var ruta: Array = []
var trabajo := {}
var carro: Node3D
var mastil2: Node3D
var altura := 0.0
var pal: Node3D = null
var t_bocina := 0.0
var t_trabado := 0.0


func iniciar(n: Node, nom: String, pos: Vector3, yaw: float, color: Color) -> void:
	nave = n
	nombre = nom
	casa = pos
	casa_yaw = yaw
	position = pos
	rotation.y = yaw
	add_to_group("no_unir")
	add_to_group("elevadoristas")
	_armar(color)


func libre() -> bool:
	return trabajo.is_empty()


func asignar(t: Dictionary) -> void:
	trabajo = t
	ruta = nave.ruta_elevador(self, t)


func _process(delta: float) -> void:
	t_bocina = maxf(0.0, t_bocina - delta)
	if ruta.is_empty():
		return
	var paso: Dictionary = ruta[0]
	if paso.has("lock"):
		if nave.tomar_corredor(self):
			ruta.pop_front()
		return
	if paso.has("unlock"):
		nave.soltar_corredor(self)
		ruta.pop_front()
		return
	if paso.has("h"):
		var h: float = paso["h"]
		altura = move_toward(altura, h, HIDRAULICA * delta)
		_aplicar_altura()
		if absf(altura - h) < 0.001:
			ruta.pop_front()
		return
	if paso.has("yaw"):
		if _girar_a(float(paso["yaw"]), delta):
			ruta.pop_front()
		return
	if paso.has("tomar"):
		ruta.pop_front()
		_tomar()
		return
	if paso.has("dejar"):
		ruta.pop_front()
		_dejar()
		return
	if paso.has("fin"):
		ruta.pop_front()
		trabajo = {}
		nave.trabajo_terminado(self)
		return
	# Moverse al próximo punto
	var p: Vector3 = paso["p"]
	var rev: bool = paso.get("rev", false)
	var d := p - position
	d.y = 0.0
	if d.length() < 0.04:
		position = Vector3(p.x, position.y, p.z)
		ruta.pop_front()
		return
	var dirv := d.normalized()
	var fwd := -dirv if rev else dirv
	var yaw := atan2(-fwd.x, -fwd.z)
	if not _girar_a(yaw, delta) and absf(wrapf(yaw - rotation.y, -PI, PI)) > 0.12:
		return
	if _bloqueado(dirv, delta):
		return
	var v := VEL * (0.5 if rev else 1.0)
	if pal:
		v *= 0.8
	position += dirv * minf(v * delta, d.length())


func _girar_a(yaw: float, delta: float) -> bool:
	rotation.y = rotate_toward(rotation.y, yaw, GIRO * delta)
	return absf(wrapf(yaw - rotation.y, -PI, PI)) < 0.01


# Se frena si tenés al jugador (o a otro montacargas) adelante
func _bloqueado(dirv: Vector3, delta: float) -> bool:
	var otros: Array = []
	var j = nave.main.get("jugador")
	if j:
		otros.append(j)
	if nave.mc:
		otros.append(nave.mc)
	var rt = nave.main.get_node_or_null("Retractil")
	if rt:
		otros.append(rt)
	var trabado_por_otro := false
	for e in get_tree().get_nodes_in_group("elevadoristas"):
		if e != self:
			otros.append(e)
	for n in otros:
		var rel: Vector3 = (n as Node3D).global_position - global_position
		rel.y = 0.0
		var adel := rel.dot(dirv)
		var costado := (rel - dirv * adel).length()
		if adel > 0.2 and adel < 3.0 and costado < 1.3:
			if n.is_in_group("elevadoristas"):
				trabado_por_otro = true
				continue
			if t_bocina <= 0.0 and n == j:
				t_bocina = 6.0
				nave._toast("¡Biiip! %s te pide paso con el montacargas" % nombre, Color(0.95, 0.8, 0.3))
			return true
	if trabado_por_otro:
		# Si dos se traban de frente, después de un rato uno pasa igual
		t_trabado += delta
		if t_trabado < 3.0:
			return true
	t_trabado = 0.0
	return false


func _tomar() -> void:
	var p: Node3D = trabajo.get("pal")
	if p == null or not is_instance_valid(p) or p.get_parent() != nave.main:
		nave.trabajo_perdido(self, trabajo)
		ruta = nave.ruta_a_casa(self)
		return
	pal = p
	(p as CollisionObject3D).collision_layer = 0
	p.reparent(carro)
	p.position = Vector3(0.0, 0.07, -0.5)
	p.rotation = Vector3.ZERO


func _dejar() -> void:
	if pal == null or not is_instance_valid(pal):
		pal = null
		return
	nave.estibar(pal, trabajo["dest"])
	pal = null


func _aplicar_altura() -> void:
	carro.position.y = altura
	mastil2.position.y = maxf(0.0, altura - 1.5)


# ---------- Modelo ----------

func _armar(color: Color) -> void:
	var m_cuerpo := _mat(color, 0.5)
	var m_gris := _mat(Color(0.18, 0.19, 0.20), 0.7)
	var m_negro := _mat(Color(0.03, 0.03, 0.03), 0.9)
	var m_acero := _mat(Color(0.55, 0.57, 0.60), 0.4)
	var m_chaleco := _mat(Color(0.95, 0.55, 0.1), 0.8)
	var m_piel := _mat(Color(0.78, 0.6, 0.48), 0.9)
	var m_jean := _mat(Color(0.2, 0.25, 0.4), 0.9)
	var m_casco := _mat(Color(0.95, 0.95, 0.95), 0.5)
	_caja(self, Vector3(0, 0.55, 0.35), Vector3(1.1, 0.7, 1.7), m_cuerpo)
	_caja(self, Vector3(0, 0.65, 1.35), Vector3(1.1, 0.9, 0.5), m_gris)
	_caja(self, Vector3(0, 0.95, -0.35), Vector3(0.7, 0.3, 0.5), m_cuerpo)
	_caja(self, Vector3(0, 0.96, 0.5), Vector3(0.5, 0.12, 0.5), m_negro)
	_caja(self, Vector3(0, 1.3, 0.78), Vector3(0.5, 0.55, 0.08), m_negro)
	for sx in [-0.5, 0.5]:
		_caja(self, Vector3(sx, 1.5, -0.5), Vector3(0.05, 1.2, 0.05), m_gris)
		_caja(self, Vector3(sx, 1.5, 0.95), Vector3(0.05, 1.2, 0.05), m_gris)
	_caja(self, Vector3(0, 2.1, 0.225), Vector3(1.2, 0.05, 1.6), m_gris)
	for z in [-0.25, 1.0]:
		for sx in [-0.52, 0.52]:
			var r := MeshInstance3D.new()
			var cil := CylinderMesh.new()
			cil.top_radius = 0.3
			cil.bottom_radius = 0.3
			cil.height = 0.22
			r.mesh = cil
			r.material_override = m_negro
			r.rotation_degrees.z = 90.0
			r.position = Vector3(sx, 0.3, z)
			add_child(r)
	for sx in [-0.32, 0.32]:
		_caja(self, Vector3(sx, 1.2, -0.95), Vector3(0.08, 2.4, 0.1), m_gris)
	_caja(self, Vector3(0, 2.4, -0.95), Vector3(0.72, 0.08, 0.1), m_gris)
	mastil2 = Node3D.new()
	add_child(mastil2)
	for sx in [-0.25, 0.25]:
		_caja(mastil2, Vector3(sx, 1.25, -0.99), Vector3(0.07, 2.3, 0.08), m_acero)
	_caja(mastil2, Vector3(0, 2.38, -0.99), Vector3(0.58, 0.07, 0.08), m_acero)
	carro = Node3D.new()
	carro.position = Vector3(0, 0, -1.05)
	add_child(carro)
	_caja(carro, Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.05), m_acero)
	for sx in [-0.3, 0.3]:
		_caja(carro, Vector3(sx, 0.04, -0.5), Vector3(0.12, 0.06, 1.0), m_acero)
	# Baliza naranja
	_caja(self, Vector3(0.4, 2.2, 0.9), Vector3(0.1, 0.12, 0.1), _mat(Color(1.0, 0.55, 0.0), 0.3))
	# Conductor sentado
	_caja(self, Vector3(-0.12, 1.12, 0.3), Vector3(0.14, 0.14, 0.5), m_jean)
	_caja(self, Vector3(0.12, 1.12, 0.3), Vector3(0.14, 0.14, 0.5), m_jean)
	_caja(self, Vector3(0, 1.4, 0.55), Vector3(0.42, 0.55, 0.26), m_chaleco)
	_caja(self, Vector3(0, 1.8, 0.52), Vector3(0.2, 0.22, 0.22), m_piel)
	_caja(self, Vector3(0, 1.94, 0.52), Vector3(0.26, 0.1, 0.27), m_casco)
	var l := Label3D.new()
	l.text = nombre
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 36
	l.pixel_size = 0.005
	l.outline_size = 8
	l.modulate = Color(0.95, 0.9, 0.7)
	l.position = Vector3(0, 2.55, 0.3)
	add_child(l)
	var foco := SpotLight3D.new()
	foco.position = Vector3(0, 0.9, -1.0)
	foco.rotation_degrees.x = -5.0
	foco.spot_range = 10.0
	foco.spot_angle = 28.0
	foco.light_energy = 1.6
	foco.light_color = Color(1.0, 0.92, 0.75)
	add_child(foco)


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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(mi)
	return mi
